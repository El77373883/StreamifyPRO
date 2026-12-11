import SwiftUI

// MARK: - PLAN

enum PlanStreamify: String {
    case gratis = "Gratis"
    case premium = "Premium"
    case familiar = "Familiar"

    init(_ texto: String) {
        self = PlanStreamify(rawValue: texto) ?? .gratis
    }

    var esDePago: Bool { self != .gratis }
    var esFamiliar: Bool { self == .familiar }

    /// Nombre de la pestaña: Gratis y Premium ven "Premium", Familiar ve "Familiar".
    var tituloPestana: String { self == .familiar ? "Familiar" : "Premium" }
    var iconoPestana: String { self == .familiar ? "person.2.fill" : "crown.fill" }
}

// MARK: - CALIDAD DE AUDIO

enum CalidadAudio: String, CaseIterable, Identifiable {
    case estandar, alta, maxima

    var id: String { rawValue }

    var titulo: String {
        switch self {
        case .estandar: return "Estándar"
        case .alta: return "Alta"
        case .maxima: return "Máxima"
        }
    }

    var detalle: String {
        switch self {
        case .estandar: return "128 kbps • Ahorra datos"
        case .alta: return "256 kbps • Equilibrada"
        case .maxima: return "320 kbps • La mejor calidad"
        }
    }

    var requierePago: Bool { self != .estandar }
}

/// Para consultar la calidad efectiva desde cualquier parte (por ejemplo el Reproductor).
/// Si el plan es Gratis siempre devuelve .estandar.
enum AjustesAudio {
    static var calidad: CalidadAudio {
        let defaults = UserDefaults.standard
        let plan = PlanStreamify(defaults.string(forKey: "streamify_plan") ?? "Gratis")
        guard plan.esDePago,
              let guardada = CalidadAudio(
                rawValue: defaults.string(forKey: "streamify_calidad") ?? ""
              ) else {
            return .estandar
        }
        return guardada
    }
}

// MARK: - FAMILIA

struct MiembroFamilia: Identifiable, Codable, Equatable {
    var id = UUID()
    var nombre: String
}

// MARK: - PREMIUM

struct PremiumView: View {

    @AppStorage("streamify_plan")
    private var planTexto = "Gratis"

    @AppStorage("streamify_nombre")
    private var nombreTitular = "Usuario Streamify"

    @AppStorage("streamify_calidad")
    private var calidadRaw = CalidadAudio.estandar.rawValue

    @AppStorage("streamify_miembros_familia")
    private var miembrosRaw = ""

    @State private var mostrarPlanes = false
    @State private var mostrarPersonalizarLetras = false
    @State private var nuevoMiembro = ""
    @State private var avisoFamilia = ""

    private let maxCuentas = 6

    private var plan: PlanStreamify { PlanStreamify(planTexto) }

    private var calidad: CalidadAudio {
        plan.esDePago
        ? (CalidadAudio(rawValue: calidadRaw) ?? .estandar)
        : .estandar
    }

    // MARK: Miembros guardados

    private var miembros: [MiembroFamilia] {
        guard let datos = miembrosRaw.data(using: .utf8),
              let lista = try? JSONDecoder().decode([MiembroFamilia].self, from: datos)
        else { return [] }
        return lista
    }

    private func guardarMiembros(_ lista: [MiembroFamilia]) {
        if let datos = try? JSONEncoder().encode(lista),
           let texto = String(data: datos, encoding: .utf8) {
            miembrosRaw = texto
        }
    }

    private func agregarMiembro() {
        let nombre = String(
            nuevoMiembro
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .prefix(30)
        )
        guard !nombre.isEmpty else { return }

        var lista = miembros

        guard lista.count + 1 < maxCuentas else {
            avisoFamilia = "Llegaste al máximo de \(maxCuentas) cuentas."
            return
        }

        guard !lista.contains(where: {
            $0.nombre.localizedCaseInsensitiveCompare(nombre) == .orderedSame
        }) else {
            avisoFamilia = "Ya existe un perfil con ese nombre."
            return
        }

        lista.append(MiembroFamilia(nombre: nombre))
        guardarMiembros(lista)
        nuevoMiembro = ""
        avisoFamilia = ""
    }

    private func quitarMiembro(_ miembro: MiembroFamilia) {
        guardarMiembros(miembros.filter { $0.id != miembro.id })
        avisoFamilia = ""
    }

    // MARK: Body

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    encabezado
                    tarjetaBeneficios
                    seccionCalidad
                    seccionLetras
                    seccionFamilia
                    botonPlanes
                }
                .padding()
            }
            .background(Color.black)
            .navigationTitle(plan.tituloPestana)
            .sheet(isPresented: $mostrarPlanes) {
                NavigationStack {
                    PlanesStreamify(plan: $planTexto)
                        .toolbar {
                            ToolbarItem(placement: .navigationBarTrailing) {
                                Button("Listo") {
                                    mostrarPlanes = false
                                }
                                .foregroundColor(.green)
                            }
                        }
                }
                .preferredColorScheme(.dark)
            }
            .sheet(isPresented: $mostrarPersonalizarLetras) {
                PersonalizarLetrasView()
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                    .preferredColorScheme(.dark)
            }
        }
    }

    // MARK: Encabezado

    private var encabezado: some View {
        VStack(spacing: 14) {
            Image(systemName: plan.iconoPestana)
                .font(.system(size: 70))
                .foregroundColor(.green)
                .padding(.top, 10)

            Text("Streamify \(plan.rawValue)")
                .font(.largeTitle.bold())
                .foregroundColor(.white)

            Text(descripcionPlanActual)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
        }
    }

    private var tarjetaBeneficios: some View {
        tarjeta("Beneficios de tu plan actual", icono: "checkmark.seal.fill") {
            ForEach(beneficiosActuales, id: \.self) { item in
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                    Text(item)
                        .foregroundColor(.white)
                }
            }
        }
    }

    // MARK: Calidad de audio

    private var seccionCalidad: some View {
        tarjeta("Calidad de audio", icono: "waveform") {
            ForEach(CalidadAudio.allCases) { opcion in
                let bloqueada = opcion.requierePago && !plan.esDePago

                Button {
                    if bloqueada {
                        mostrarPlanes = true
                    } else {
                        calidadRaw = opcion.rawValue
                    }
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(opcion.titulo)
                                .font(.headline)
                                .foregroundColor(bloqueada ? .gray : .white)

                            Text(opcion.detalle)
                                .font(.caption)
                                .foregroundColor(.gray)
                        }

                        Spacer()

                        if bloqueada {
                            Image(systemName: "lock.fill")
                                .foregroundColor(.gray)
                        } else if calidad == opcion {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                        } else {
                            Image(systemName: "circle")
                                .foregroundColor(.gray)
                        }
                    }
                    .padding(14)
                    .background(Color.white.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(
                                calidad == opcion && !bloqueada
                                ? Color.green : Color.clear,
                                lineWidth: 1.5
                            )
                    }
                }
                .buttonStyle(.plain)
            }

            if !plan.esDePago {
                Text("Con el plan Gratis solo puedes escuchar en calidad estándar. Pásate a Premium o Familiar para elegir una mejor.")
                    .font(.caption)
                    .foregroundColor(.green)
            }
        }
    }

    // MARK: Letras

    private var seccionLetras: some View {
        tarjeta("Personalización de letras", icono: "paintpalette.fill") {
            Button {
                if plan.esDePago {
                    mostrarPersonalizarLetras = true
                } else {
                    mostrarPlanes = true
                }
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Colores y efectos")
                            .font(.headline)
                            .foregroundColor(plan.esDePago ? .white : .gray)

                        Text("Neón, brillo, arcoíris y más")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }

                    Spacer()

                    Image(systemName: plan.esDePago ? "chevron.right" : "lock.fill")
                        .foregroundColor(.gray)
                }
                .padding(14)
                .background(Color.white.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)

            if !plan.esDePago {
                Text("Disponible en Premium y Familiar.")
                    .font(.caption)
                    .foregroundColor(.green)
            }
        }
    }

    // MARK: Familia

    private var seccionFamilia: some View {
        tarjeta("Cuentas familiares", icono: "person.2.fill") {
            if plan.esFamiliar {
                Text("\(miembros.count + 1) de \(maxCuentas) cuentas")
                    .font(.caption)
                    .foregroundColor(.gray)

                filaMiembro(nombre: nombreTitular, detalle: "Titular", quitar: nil)

                ForEach(miembros) { miembro in
                    filaMiembro(
                        nombre: miembro.nombre,
                        detalle: "Miembro de la familia",
                        quitar: { quitarMiembro(miembro) }
                    )
                }

                if miembros.count + 1 < maxCuentas {
                    HStack(spacing: 10) {
                        TextField("Nombre del nuevo perfil", text: $nuevoMiembro)
                            .foregroundColor(.white)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.words)
                            .submitLabel(.done)
                            .onSubmit { agregarMiembro() }
                            .padding(12)
                            .background(Color.white.opacity(0.08))
                            .clipShape(RoundedRectangle(cornerRadius: 10))

                        Button {
                            agregarMiembro()
                        } label: {
                            Text("Agregar")
                                .font(.subheadline.bold())
                                .foregroundColor(.black)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                                .background(Color.green)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    Text("Ya usaste las \(maxCuentas) cuentas de tu plan.")
                        .font(.caption)
                        .foregroundColor(.gray)
                }

                if !avisoFamilia.isEmpty {
                    Text(avisoFamilia)
                        .font(.caption)
                        .foregroundColor(.red)
                }

                Text("Los perfiles se guardan en este iPhone.")
                    .font(.caption2)
                    .foregroundColor(.gray)

            } else {
                Button {
                    mostrarPlanes = true
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Agregar cuentas")
                                .font(.headline)
                                .foregroundColor(.gray)

                            Text("Hasta \(maxCuentas) perfiles en tu familia")
                                .font(.caption)
                                .foregroundColor(.gray)
                        }

                        Spacer()

                        Image(systemName: "lock.fill")
                            .foregroundColor(.gray)
                    }
                    .padding(14)
                    .background(Color.white.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)

                Text("Solo disponible en el plan Familiar.")
                    .font(.caption)
                    .foregroundColor(.green)
            }
        }
    }

    private func filaMiembro(
        nombre: String,
        detalle: String,
        quitar: (() -> Void)?
    ) -> some View {
        HStack(spacing: 12) {
            Text(String(nombre.prefix(1)).uppercased())
                .font(.headline.bold())
                .foregroundColor(.black)
                .frame(width: 38, height: 38)
                .background(Color.green)
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(nombre)
                    .font(.headline)
                    .foregroundColor(.white)
                    .lineLimit(1)

                Text(detalle)
                    .font(.caption)
                    .foregroundColor(.gray)
            }

            Spacer()

            if let quitar {
                Button(action: quitar) {
                    Image(systemName: "trash")
                        .foregroundColor(.red)
                        .padding(8)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Quitar a \(nombre)")
            }
        }
        .padding(10)
        .background(Color.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: Botón de planes

    private var botonPlanes: some View {
        Button {
            mostrarPlanes = true
        } label: {
            Text(textoBotonPlanes)
                .font(.headline)
                .foregroundColor(.black)
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.green)
                .clipShape(Capsule())
        }
    }

    private var textoBotonPlanes: String {
        switch plan {
        case .gratis: return "Mejorar a Premium o Familiar"
        case .premium: return "Pasar a Familiar o cambiar mi plan"
        case .familiar: return "Ver o cambiar mi plan"
        }
    }

    // MARK: Contenedor reutilizable

    private func tarjeta<Contenido: View>(
        _ titulo: String,
        icono: String,
        @ViewBuilder contenido: () -> Contenido
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(titulo, systemImage: icono)
                .font(.headline)
                .foregroundColor(.green)

            contenido()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(white: 0.13))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    // MARK: Textos por plan

    private var descripcionPlanActual: String {
        switch plan {
        case .premium:
            return "Plan de pago activo: descargas ilimitadas, mejor calidad y todas las opciones desbloqueadas."
        case .familiar:
            return "Plan Familiar de pago activo: comparte música en alta calidad, sin anuncios ni límites."
        case .gratis:
            return "Plan Gratis: hasta 30 descargas, 16 next hasta mañana, calidad estándar y con anuncios."
        }
    }

    private var beneficiosActuales: [String] {
        switch plan {
        case .premium:
            return [
                "Descargas ilimitadas",
                "Next ilimitados",
                "Elige tu calidad de audio",
                "Sin anuncios",
                "Personalización completa de letras",
                "Título con efectos: brillo, neón, arcoíris, fuego, hielo y dorado",
                "Colores y tipos de letra para el título",
                "Velocidad de reproducción (0.75x a 1.5x)",
                "Cambia el color de toda la app",
                "Insignia Premium en tu perfil"
            ]
        case .familiar:
            return [
                "Todo lo incluido en Streamify Premium",
                "Hasta 6 miembros en familia",
                "Descargas y next ilimitados",
                "Elige tu calidad de audio",
                "Sin anuncios y opciones completas",
                "Título con 6 efectos, colores y tipos de letra",
                "Velocidad de reproducción y color de la app",
                "Insignia Familiar en tu perfil"
            ]
        case .gratis:
            return [
                "Hasta 30 canciones descargables",
                "16 next (se reinician hasta mañana)",
                "Calidad de audio estándar",
                "Incluye anuncios"
            ]
        }
    }
}
