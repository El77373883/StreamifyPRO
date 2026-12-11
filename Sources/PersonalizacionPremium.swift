import SwiftUI

// MARK: - ¿EL USUARIO TIENE PLAN DE PAGO?

enum AccesoPremium {
    static var activo: Bool {
        PlanStreamify(UserDefaults.standard.string(forKey: "streamify_plan") ?? "Gratis").esDePago
    }
}

// MARK: - EFECTOS DEL TÍTULO

enum EfectoTitulo: String, CaseIterable, Identifiable {
    case ninguno = "Normal"
    case brillo = "Brillo"
    case neon = "Neón"
    case arcoiris = "Arcoíris"
    case fuego = "Fuego"
    case hielo = "Hielo"
    case dorado = "Dorado"

    var id: String { rawValue }

    var icono: String {
        switch self {
        case .ninguno: return "textformat"
        case .brillo: return "sparkles"
        case .neon: return "lightbulb.max.fill"
        case .arcoiris: return "rainbow"
        case .fuego: return "flame.fill"
        case .hielo: return "snowflake"
        case .dorado: return "crown.fill"
        }
    }

    /// Estos efectos usan el color que elijas
    var usaColor: Bool {
        self == .ninguno || self == .brillo || self == .neon
    }
}

/// Aplica el efecto elegido a un texto
struct EstiloTituloModifier: ViewModifier {
    let efecto: EfectoTitulo
    let color: Color

    @ViewBuilder
    func body(content: Content) -> some View {
        switch efecto {
        case .ninguno:
            content.foregroundColor(color)

        case .brillo:
            content
                .foregroundColor(color)
                .shadow(color: color.opacity(0.9), radius: 6)
                .shadow(color: color.opacity(0.6), radius: 14)

        case .neon:
            content
                .foregroundColor(.white)
                .shadow(color: color, radius: 2)
                .shadow(color: color, radius: 7)
                .shadow(color: color.opacity(0.8), radius: 16)

        case .arcoiris:
            TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { tl in
                let t = tl.date.timeIntervalSinceReferenceDate
                content
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.red, .orange, .yellow, .green, .cyan, .blue, .purple, .red],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .hueRotation(.degrees((t * 60).truncatingRemainder(dividingBy: 360)))
                    .shadow(color: .white.opacity(0.25), radius: 4)
            }

        case .fuego:
            content
                .foregroundStyle(
                    LinearGradient(
                        colors: [.yellow, .orange, .red],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .shadow(color: .orange.opacity(0.9), radius: 6)
                .shadow(color: .red.opacity(0.6), radius: 14)

        case .hielo:
            content
                .foregroundStyle(
                    LinearGradient(
                        colors: [.white, Color(red: 0.6, green: 0.9, blue: 1), .cyan],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .shadow(color: .cyan.opacity(0.9), radius: 6)
                .shadow(color: .blue.opacity(0.5), radius: 14)

        case .dorado:
            content
                .foregroundStyle(
                    LinearGradient(
                        colors: [
                            Color(red: 1.0, green: 0.93, blue: 0.6),
                            Color(red: 0.85, green: 0.62, blue: 0.13),
                            Color(red: 1.0, green: 0.84, blue: 0.4)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .shadow(color: Color(red: 0.6, green: 0.4, blue: 0.0).opacity(0.8), radius: 3, y: 2)
        }
    }
}

// MARK: - COLORES

enum ColorPremium: String, CaseIterable, Identifiable {
    case blanco, verde, cian, azul, morado, rosa, rojo, naranja, amarillo

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .blanco: return .white
        case .verde: return .green
        case .cian: return .cyan
        case .azul: return Color(red: 0.25, green: 0.55, blue: 1)
        case .morado: return .purple
        case .rosa: return .pink
        case .rojo: return .red
        case .naranja: return .orange
        case .amarillo: return .yellow
        }
    }

    static func desde(_ clave: String) -> Color {
        ColorPremium(rawValue: clave)?.color ?? .white
    }
}

// MARK: - TIPOS DE LETRA

enum LetraTitulo: String, CaseIterable, Identifiable {
    case normal = "Normal"
    case redondeada = "Redondeada"
    case elegante = "Elegante"
    case maquina = "Máquina"

    var id: String { rawValue }

    var diseno: Font.Design {
        switch self {
        case .normal: return .default
        case .redondeada: return .rounded
        case .elegante: return .serif
        case .maquina: return .monospaced
        }
    }
}

// MARK: - TEMA DE LA APP

enum TemaApp {
    static func color(_ clave: String) -> Color {
        ColorPremium(rawValue: clave)?.color ?? .green
    }
}

// MARK: - CONFIGURACIÓN GUARDADA DEL TÍTULO

struct EstiloTitulo {
    var efecto: EfectoTitulo
    var color: Color
    var diseno: Font.Design

    /// Lo que el usuario eligió (si no es Premium, regresa el estilo normal)
    static func actual(
        efecto: String,
        color: String,
        letra: String,
        premium: Bool
    ) -> EstiloTitulo {
        guard premium else {
            return EstiloTitulo(efecto: .ninguno, color: .white, diseno: .default)
        }
        return EstiloTitulo(
            efecto: EfectoTitulo(rawValue: efecto) ?? .ninguno,
            color: ColorPremium.desde(color),
            diseno: (LetraTitulo(rawValue: letra) ?? .normal).diseno
        )
    }
}

// MARK: - PANTALLA DE PERSONALIZACIÓN PREMIUM

struct PersonalizacionPremiumView: View {
    @ObservedObject var reproductor: Reproductor
    @Environment(\.dismiss) private var dismiss

    @AppStorage("streamify_plan") private var plan = "Gratis"
    @AppStorage("streamify_titulo_efecto") private var efecto = EfectoTitulo.ninguno.rawValue
    @AppStorage("streamify_titulo_color") private var colorTitulo = ColorPremium.blanco.rawValue
    @AppStorage("streamify_titulo_letra") private var letra = LetraTitulo.normal.rawValue
    @AppStorage("streamify_color_tema") private var colorTema = ColorPremium.verde.rawValue

    private var esPremium: Bool { PlanStreamify(plan).esDePago }

    private var estilo: EstiloTitulo {
        EstiloTitulo.actual(efecto: efecto, color: colorTitulo, letra: letra, premium: true)
    }

    private let columnas = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {

                    if !esPremium {
                        avisoBloqueado
                    }

                    // VISTA PREVIA
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Vista previa")
                            .font(.caption.bold())
                            .foregroundColor(.gray)

                        Text(reproductor.cancionActual?.titulo ?? "Tu canción favorita")
                            .font(.system(.title, design: estilo.diseno).bold())
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .modifier(EstiloTituloModifier(efecto: estilo.efecto, color: estilo.color))
                            .padding(.vertical, 18)
                            .padding(.horizontal, 16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(white: 0.1))
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }

                    // EFECTOS
                    seccion("Efecto del título") {
                        LazyVGrid(columns: columnas, spacing: 10) {
                            ForEach(EfectoTitulo.allCases) { e in
                                Button {
                                    efecto = e.rawValue
                                } label: {
                                    VStack(spacing: 8) {
                                        Text("Aa")
                                            .font(.system(.title2, design: estilo.diseno).bold())
                                            .modifier(EstiloTituloModifier(efecto: e, color: estilo.color))
                                        HStack(spacing: 4) {
                                            Image(systemName: e.icono)
                                            Text(e.rawValue)
                                        }
                                        .font(.caption)
                                        .foregroundColor(.white)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 86)
                                    .background(Color(white: 0.12))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12)
                                            .stroke(efecto == e.rawValue ? Color.green : Color.clear, lineWidth: 2)
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // COLOR DEL TÍTULO
                    seccion(
                        "Color del título",
                        nota: estilo.efecto.usaColor ? nil : "El efecto \(estilo.efecto.rawValue) usa sus propios colores."
                    ) {
                        selectorColores(seleccion: $colorTitulo)
                    }

                    // TIPO DE LETRA
                    seccion("Tipo de letra") {
                        HStack(spacing: 8) {
                            ForEach(LetraTitulo.allCases) { l in
                                Button {
                                    letra = l.rawValue
                                } label: {
                                    VStack(spacing: 4) {
                                        Text("Aa")
                                            .font(.system(.title3, design: l.diseno).bold())
                                        Text(l.rawValue)
                                            .font(.caption2)
                                    }
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 62)
                                    .background(Color(white: 0.12))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10)
                                            .stroke(letra == l.rawValue ? Color.green : Color.clear, lineWidth: 2)
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // VELOCIDAD
                    seccion("Velocidad de reproducción") {
                        HStack(spacing: 8) {
                            ForEach([Float(0.75), 1.0, 1.25, 1.5], id: \.self) { v in
                                Button {
                                    reproductor.cambiarVelocidad(v)
                                } label: {
                                    Text(v == 1 ? "1x" : String(format: "%gx", Double(v)))
                                        .font(.subheadline.bold())
                                        .foregroundColor(reproductor.velocidad == v ? .black : .white)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 40)
                                        .background(reproductor.velocidad == v ? Color.green : Color(white: 0.12))
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // TEMA DE LA APP
                    seccion("Color de la app", nota: "Cambia el color de los botones y pestañas.") {
                        selectorColores(seleccion: $colorTema, incluirBlanco: false)
                    }

                    Button {
                        efecto = EfectoTitulo.ninguno.rawValue
                        colorTitulo = ColorPremium.blanco.rawValue
                        letra = LetraTitulo.normal.rawValue
                        colorTema = ColorPremium.verde.rawValue
                        reproductor.cambiarVelocidad(1)
                    } label: {
                        Text("Restablecer todo")
                            .font(.subheadline)
                            .foregroundColor(.gray)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding()
                .disabled(!esPremium)
                .opacity(esPremium ? 1 : 0.45)
            }
            .background(Color.black)
            .navigationTitle("Personalización")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }
                        .foregroundColor(.green)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var avisoBloqueado: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock.fill")
                .font(.title2)
                .foregroundColor(.yellow)
            VStack(alignment: .leading, spacing: 3) {
                Text("Exclusivo de Premium y Familiar")
                    .font(.headline)
                    .foregroundColor(.white)
                Text("Hazte Premium en la pestaña Premium para desbloquear efectos, colores, velocidad y más.")
                    .font(.caption)
                    .foregroundColor(.gray)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(white: 0.12))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func seccion<C: View>(
        _ titulo: String,
        nota: String? = nil,
        @ViewBuilder contenido: () -> C
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(titulo)
                .font(.headline)
                .foregroundColor(.white)
            if let nota {
                Text(nota)
                    .font(.caption)
                    .foregroundColor(.gray)
            }
            contenido()
        }
    }

    private func selectorColores(seleccion: Binding<String>, incluirBlanco: Bool = true) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(ColorPremium.allCases.filter { incluirBlanco || $0 != .blanco }) { c in
                    Button {
                        seleccion.wrappedValue = c.rawValue
                    } label: {
                        Circle()
                            .fill(c.color)
                            .frame(width: 38, height: 38)
                            .overlay(
                                Circle()
                                    .stroke(Color.white, lineWidth: seleccion.wrappedValue == c.rawValue ? 3 : 0)
                                    .padding(-4)
                            )
                            .padding(5)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

// MARK: - INSIGNIA PREMIUM (corona junto al nombre)

struct InsigniaPremium: View {
    let plan: String

    var body: some View {
        if PlanStreamify(plan).esDePago {
            HStack(spacing: 4) {
                Image(systemName: PlanStreamify(plan).esFamiliar ? "person.2.fill" : "crown.fill")
                Text(plan.uppercased())
            }
            .font(.caption2.bold())
            .foregroundColor(.black)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                LinearGradient(
                    colors: [
                        Color(red: 1.0, green: 0.88, blue: 0.4),
                        Color(red: 0.9, green: 0.65, blue: 0.15)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .clipShape(Capsule())
        }
    }
}
