import SwiftUI
import UIKit

// MARK: - SUSCRIPCIÓN POR TARJETA DE REGALO

enum SuscripcionRegalo {
    static let urlCanjear = "https://hypenmedia.duckdns.org/api/canjear"
    static let claveVence = "streamify_plan_vence"

    /// Fecha en que se acaba el plan canjeado (nil si no hay)
    static var vence: Date? {
        let t = UserDefaults.standard.double(forKey: claveVence)
        return t > 0 ? Date(timeIntervalSince1970: t) : nil
    }

    /// Si el plan de regalo ya se venció, regresa a Gratis
    static func revisarVencimiento() {
        guard let vence, Date() >= vence else { return }
        let d = UserDefaults.standard
        d.set("Gratis", forKey: "streamify_plan")
        d.set(false, forKey: "streamify_calidad_alta")
        d.removeObject(forKey: claveVence)
    }

    /// Activa el plan. Si ya tenías el mismo plan activo, se suman los días.
    @discardableResult
    static func aplicar(plan: String, dias: Int) -> Date {
        let d = UserDefaults.standard
        let planActual = d.string(forKey: "streamify_plan") ?? "Gratis"
        var inicio = Date()
        if planActual == plan, let vence, vence > inicio {
            inicio = vence
        }
        let nuevoVence = inicio.addingTimeInterval(Double(dias) * 86_400)
        d.set(plan, forKey: "streamify_plan")
        d.set(true, forKey: "streamify_calidad_alta")
        d.set(nuevoVence.timeIntervalSince1970, forKey: claveVence)
        return nuevoVence
    }

    static func textoFecha(_ fecha: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_MX")
        f.dateFormat = "d 'de' MMMM 'de' yyyy"
        return f.string(from: fecha)
    }

    private struct Respuesta: Decodable {
        let ok: Bool?
        let plan: String?
        let dias: Int?
        let vence: Double?
        let cuenta: CuentaRemota?
        let error: String?
    }

    enum Resultado {
        case exito(plan: String, vence: Date)
        case error(String)
    }

    static func canjear(_ codigo: String, nombre: String) async -> Resultado {
        guard CuentaStreamify.conSesion else {
            return .error("Inicia sesión para canjear tu código.")
        }
        guard let url = URL(string: urlCanjear) else { return .error("Error interno") }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 20
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(CuentaStreamify.token)", forHTTPHeaderField: "Authorization")
        req.httpBody = try? JSONSerialization.data(withJSONObject: [
            "codigo": codigo,
            "nombre": nombre,
            "dispositivo": UIDevice.current.identifierForVendor?.uuidString ?? ""
        ])

        do {
            let (data, _) = try await URLSession.shared.data(for: req)
            let r = try JSONDecoder().decode(Respuesta.self, from: data)
            if r.ok == true, let cuenta = r.cuenta {
                await MainActor.run { CuentaStreamify.aplicar(cuenta) }
                return .exito(
                    plan: cuenta.plan,
                    vence: Date(timeIntervalSince1970: cuenta.vence / 1000)
                )
            }
            return .error(r.error ?? "No se pudo canjear el código")
        } catch {
            return .error("Sin conexión. Revisa tu internet e intenta otra vez.")
        }
    }
}

// MARK: - PANTALLA PARA CANJEAR

struct CanjearCodigoView: View {
    /// false cuando ya viene dentro de otra pantalla con su barra (menú lateral)
    var propiaNavegacion = true

    @Environment(\.dismiss) private var dismiss
    @AppStorage("streamify_nombre") private var nombre = "Usuario Streamify"

    @State private var codigo = ""
    @State private var cargando = false
    @State private var error = ""
    @State private var exito: (plan: String, vence: Date)?
    @State private var animar = false
    @FocusState private var enfocado: Bool

    private let verde = Color(red: 0.11, green: 0.84, blue: 0.38)

    var body: some View {
        if propiaNavegacion {
            NavigationStack {
                contenido
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(exito == nil ? "Cancelar" : "Listo") { dismiss() }
                                .foregroundColor(verde)
                        }
                    }
            }
            .preferredColorScheme(.dark)
        } else {
            contenido
        }
    }

    private var contenido: some View {
        ScrollView {
            VStack(spacing: 22) {
                if let exito {
                    vistaExito(exito.plan, exito.vence)
                } else {
                    formulario
                }
            }
            .padding(24)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(Color.black.ignoresSafeArea())
        .navigationTitle("Canjear código")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var formulario: some View {
        VStack(spacing: 22) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [verde, Color(red: 0.55, green: 0.35, blue: 0.95)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 110, height: 110)
                    .shadow(color: verde.opacity(0.5), radius: 20)
                Image(systemName: "gift.fill")
                    .font(.system(size: 48, weight: .bold))
                    .foregroundColor(.black)
            }
            .padding(.top, 20)

            VStack(spacing: 6) {
                Text("Tarjeta de regalo")
                    .font(.title.bold())
                Text("Escribe el código de tu tarjeta para activar Streamify Premium o Familiar.")
                    .font(.subheadline)
                    .foregroundColor(.gray)
                    .multilineTextAlignment(.center)
            }

            TextField("STRM-XXXX-XXXX-XXXX", text: $codigo)
                .font(.system(size: 20, weight: .bold, design: .monospaced))
                .multilineTextAlignment(.center)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .keyboardType(.asciiCapable)
                .submitLabel(.done)
                .focused($enfocado)
                .onSubmit(canjear)
                .padding(.vertical, 16)
                .background(Color(white: 0.13))
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay {
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(error.isEmpty ? Color.white.opacity(0.1) : Color.red, lineWidth: 1.5)
                }
                .onChange(of: codigo) { nuevo in
                    let formateado = formatear(nuevo)
                    if formateado != nuevo { codigo = formateado }
                    error = ""
                }

            if !error.isEmpty {
                Label(error, systemImage: "exclamationmark.circle.fill")
                    .font(.subheadline)
                    .foregroundColor(.red)
                    .multilineTextAlignment(.center)
            }

            Button(action: canjear) {
                ZStack {
                    if cargando {
                        ProgressView().tint(.black)
                    } else {
                        Text("Canjear")
                            .font(.headline)
                    }
                }
                .foregroundColor(.black)
                .frame(maxWidth: .infinity)
                .padding()
                .background(codigoCompleto ? verde : Color.gray.opacity(0.4))
                .clipShape(Capsule())
            }
            .disabled(!codigoCompleto || cargando)

            Text("Cada código se puede usar una sola vez y dura 1 mes. Se guarda en tu cuenta, así que sirve en cualquier iPhone donde entres. Si ya tienes el mismo plan, se suman los días.")
                .font(.caption)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
        }
        .onAppear { enfocado = true }
    }

    private func vistaExito(_ plan: String, _ vence: Date) -> some View {
        VStack(spacing: 20) {
            ZStack {
                ForEach(0..<8) { i in
                    Image(systemName: "sparkle")
                        .font(.system(size: 22))
                        .foregroundColor(i % 2 == 0 ? verde : .yellow)
                        .offset(
                            x: animar ? cos(Double(i) * .pi / 4) * 95 : 0,
                            y: animar ? sin(Double(i) * .pi / 4) * 95 : 0
                        )
                        .opacity(animar ? 1 : 0)
                }
                Image(systemName: plan == "Familiar" ? "person.2.fill" : "crown.fill")
                    .font(.system(size: 60, weight: .bold))
                    .foregroundColor(verde)
                    .scaleEffect(animar ? 1 : 0.2)
            }
            .frame(height: 220)

            Text("¡Listo! 🎉")
                .font(.largeTitle.bold())
            Text("Ya tienes **Streamify \(plan)**")
                .font(.title3)
            Text("Activo hasta el \(SuscripcionRegalo.textoFecha(vence))")
                .foregroundColor(.gray)

            Button {
                dismiss()
            } label: {
                Text("Empezar a escuchar")
                    .font(.headline)
                    .foregroundColor(.black)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(verde)
                    .clipShape(Capsule())
            }
            .padding(.top, 10)
        }
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.55)) { animar = true }
        }
    }

    private var codigoCompleto: Bool {
        soloLetras(codigo).count == 16
    }

    private func soloLetras(_ t: String) -> String {
        String(t.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) })
    }

    /// Pone los guiones solito: STRM-XXXX-XXXX-XXXX
    private func formatear(_ t: String) -> String {
        var s = soloLetras(t)
        if !s.hasPrefix("STRM") && s.count <= 12 && !"STRM".hasPrefix(s) {
            s = "STRM" + s
        }
        s = String(s.prefix(16))
        var partes: [String] = []
        var i = s.startIndex
        while i < s.endIndex {
            let fin = s.index(i, offsetBy: 4, limitedBy: s.endIndex) ?? s.endIndex
            partes.append(String(s[i..<fin]))
            i = fin
        }
        return partes.joined(separator: "-")
    }

    private func canjear() {
        guard codigoCompleto, !cargando else { return }
        enfocado = false
        cargando = true
        error = ""
        let texto = codigo
        Task {
            let r = await SuscripcionRegalo.canjear(texto, nombre: nombre)
            await MainActor.run {
                cargando = false
                switch r {
                case .exito(let plan, let vence):
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    withAnimation { exito = (plan, vence) }
                case .error(let mensaje):
                    UINotificationFeedbackGenerator().notificationOccurred(.error)
                    error = mensaje
                }
            }
        }
    }
}
