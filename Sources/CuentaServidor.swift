import Foundation
import UIKit

// MARK: - CUENTAS REALES (guardadas en tu servidor hypenmedia)

struct CuentaRemota: Decodable {
    let id: String
    let nombre: String
    let correo: String
    let plan: String
    let vence: Double      // milisegundos (0 = sin vencimiento)
    let creado: Double?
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
