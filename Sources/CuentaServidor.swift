import Foundation
import UIKit
import AuthenticationServices

// MARK: - CUENTAS REALES (guardadas en tu servidor hypenmedia)

struct CuentaRemota: Decodable {
    let id: String
    let nombre: String
    let correo: String
    let plan: String
    let vence: Double      // milisegundos (0 = sin vencimiento)
    let creado: Double?
    let conContrasena: Bool?
    let conGoogle: Bool?
}

enum CuentaStreamify {
    static let base = "https://hypenmedia.duckdns.org"
    static let claveToken = "streamify_token"

    static var token: String {
        UserDefaults.standard.string(forKey: claveToken) ?? ""
    }

    static var conSesion: Bool { !token.isEmpty }

    private struct Respuesta: Decodable {
        let ok: Bool?
        let token: String?
        let cuenta: CuentaRemota?
        let error: String?
    }

    enum Resultado {
        case ok(CuentaRemota)
        case error(String)
        case sesionVencida
    }

    // MARK: Peticiones

    private static func pedir(
        _ metodo: String,
        _ ruta: String,
        cuerpo: [String: String]? = nil
    ) async -> (Respuesta?, Int) {
        guard let url = URL(string: base + ruta) else { return (nil, 0) }
        var req = URLRequest(url: url)
        req.httpMethod = metodo
        req.timeoutInterval = 20
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if conSesion {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let cuerpo {
            req.httpBody = try? JSONSerialization.data(withJSONObject: cuerpo)
        }
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let codigo = (resp as? HTTPURLResponse)?.statusCode ?? 0
            return (try? JSONDecoder().decode(Respuesta.self, from: data), codigo)
        } catch {
            return (nil, 0)
        }
    }

    private static func procesar(_ r: (Respuesta?, Int)) async -> Resultado {
        let (resp, codigo) = r
        guard let resp else {
            return .error("Sin conexión. Revisa tu internet e intenta otra vez.")
        }
        if codigo == 401 && resp.token == nil && conSesion {
            return .sesionVencida
        }
        if let cuenta = resp.cuenta, resp.ok == true {
            await MainActor.run {
                if let t = resp.token { UserDefaults.standard.set(t, forKey: claveToken) }
                aplicar(cuenta)
            }
            return .ok(cuenta)
        }
        return .error(resp.error ?? "Algo salió mal. Intenta otra vez.")
    }

    static func registrar(nombre: String, correo: String, contrasena: String) async -> Resultado {
        await procesar(await pedir("POST", "/api/cuenta/registro", cuerpo: [
            "nombre": nombre, "correo": correo, "contrasena": contrasena
        ]))
    }

    static func entrar(correo: String, contrasena: String) async -> Resultado {
        await procesar(await pedir("POST", "/api/cuenta/entrar", cuerpo: [
            "correo": correo, "contrasena": contrasena
        ]))
    }

    // MARK: Entrar con Google

    /// Abre la ventanita de Google. Regresa la foto de perfil de Google (si hay).
    @MainActor
    static func entrarConGoogle() async -> (Resultado, foto: String) {
        guard let url = URL(string: base + "/auth/google") else {
            return (.error("Error interno"), "")
        }

        let regreso: URL? = await withCheckedContinuation { cont in
            let sesion = ASWebAuthenticationSession(
                url: url,
                callbackURLScheme: "streamify"
            ) { urlRegreso, _ in
                VentanaLogin.sesionActiva = nil
                cont.resume(returning: urlRegreso)
            }
            VentanaLogin.sesionActiva = sesion // se guarda para que no se cierre sola
            sesion.presentationContextProvider = VentanaLogin.compartida
            sesion.prefersEphemeralWebBrowserSession = false
            if !sesion.start() {
                VentanaLogin.sesionActiva = nil
                cont.resume(returning: nil)
            }
        }

        guard let regreso,
              let partes = URLComponents(url: regreso, resolvingAgainstBaseURL: false)
        else {
            return (.error("Cancelaste el inicio con Google"), "")
        }

        func valor(_ nombre: String) -> String {
            (partes.queryItems?.first { $0.name == nombre }?.value ?? "")
                .replacingOccurrences(of: "+", with: " ")
        }

        let error = valor("error")
        if !error.isEmpty { return (.error(error), "") }

        let tokenNuevo = valor("token")
        guard !tokenNuevo.isEmpty else {
            return (.error("No se pudo entrar con Google"), "")
        }

        UserDefaults.standard.set(tokenNuevo, forKey: claveToken)
        let r = await procesar(await pedir("GET", "/api/cuenta"))
        if case .ok = r {
            return (r, valor("foto"))
        }
        UserDefaults.standard.removeObject(forKey: claveToken)
        return (.error("No se pudo entrar con Google"), "")
    }

    // MARK: Cancelar plan y borrar cuenta

    /// Regresa la cuenta a Gratis. Devuelve un mensaje si hubo error.
    static func cancelarPlan() async -> String? {
        switch await procesar(await pedir("POST", "/api/cuenta/cancelar-plan")) {
        case .ok: return nil
        case .error(let m): return m
        case .sesionVencida:
            await MainActor.run { cerrarSesionLocal() }
            return "Tu sesión se venció. Vuelve a entrar."
        }
    }

    /// Borra la cuenta para siempre. Devuelve un mensaje si hubo error.
    static func borrarCuenta(contrasena: String) async -> String? {
        let (resp, codigo) = await pedir("POST", "/api/cuenta/borrar", cuerpo: ["contrasena": contrasena])
        guard let resp else { return "Sin conexión. Revisa tu internet e intenta otra vez." }
        if resp.ok == true {
            await MainActor.run {
                cerrarSesionLocal()
                let d = UserDefaults.standard
                d.removeObject(forKey: "streamify_nombre")
                d.removeObject(forKey: "streamify_correo")
                d.removeObject(forKey: "streamify_avatar_url")
                d.removeObject(forKey: "streamify_avatar_data")
                d.removeObject(forKey: "streamify_con_contrasena")
            }
            return nil
        }
        if codigo == 401 { await MainActor.run { cerrarSesionLocal() } }
        return resp.error ?? "No se pudo borrar la cuenta"
    }

    static func cambiarNombre(_ nombre: String) async {
        guard conSesion else { return }
        _ = await procesar(await pedir("PUT", "/api/cuenta", cuerpo: ["nombre": nombre]))
    }

    /// Trae el plan y los datos de la cuenta del servidor (al abrir la app)
    static func sincronizar() {
        guard conSesion else { return }
        Task {
            let r = await procesar(await pedir("GET", "/api/cuenta"))
            if case .sesionVencida = r {
                await MainActor.run { cerrarSesionLocal() }
            }
        }
    }

    static func cerrarSesion() {
        let tokenViejo = token
        Task {
            if !tokenViejo.isEmpty {
                _ = await pedir("POST", "/api/cuenta/salir")
            }
        }
        // Se borra después de mandar la petición (la petición ya leyó el token)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            cerrarSesionLocal()
        }
    }

    @MainActor
    static func cerrarSesionLocal() {
        let d = UserDefaults.standard
        d.removeObject(forKey: claveToken)
        d.set("Gratis", forKey: "streamify_plan")
        d.set(false, forKey: "streamify_calidad_alta")
        d.removeObject(forKey: SuscripcionRegalo.claveVence)
        d.set(false, forKey: "streamify_registrado")
    }

    /// Guarda en el iPhone lo que dice el servidor (el servidor manda)
    @MainActor
    static func aplicar(_ c: CuentaRemota) {
        let d = UserDefaults.standard
        d.set(c.nombre, forKey: "streamify_nombre")
        d.set(c.correo, forKey: "streamify_correo")
        d.set(c.conContrasena ?? true, forKey: "streamify_con_contrasena")

        let planAnterior = d.string(forKey: "streamify_plan") ?? "Gratis"
        let plan = ["Premium", "Familiar"].contains(c.plan) ? c.plan : "Gratis"
        d.set(plan, forKey: "streamify_plan")

        if plan == "Gratis" {
            d.removeObject(forKey: SuscripcionRegalo.claveVence)
            d.set(false, forKey: "streamify_calidad_alta")
        } else {
            d.set(c.vence / 1000, forKey: SuscripcionRegalo.claveVence)
            if planAnterior == "Gratis" { d.set(true, forKey: "streamify_calidad_alta") }
        }
    }
}

// Le dice a iOS sobre qué ventana mostrar el inicio con Google
final class VentanaLogin: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let compartida = VentanaLogin()
    static var sesionActiva: ASWebAuthenticationSession?

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let escenas = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return escenas.flatMap { $0.windows }.first { $0.isKeyWindow }
            ?? escenas.first?.windows.first
            ?? ASPresentationAnchor()
    }
}
