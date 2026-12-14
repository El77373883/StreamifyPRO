import SwiftUI
import UIKit

// MARK: - BARRA DE DESCARGA ÉPICA
// Barra con brillo que corre, chispas en la punta, las 4 partes marcadas
// y una explosión con palomita cuando termina.

struct BarraDescargaEpica: View {
    let progreso: Double
    let terminado: Bool

    @State private var mostrado: Double = 0
    @State private var explosion = false
    @State private var palomita = false
    @State private var flecha = false

    private let verde = Color(red: 0.11, green: 0.84, blue: 0.38)
    private let cian = Color(red: 0.10, green: 0.90, blue: 0.85)
    private let alto: CGFloat = 14

    private var frase: String {
        if terminado { return "¡Lista para escuchar sin internet!" }
        switch mostrado {
        case ..<0.01: return "Conectando…"
        case ..<0.35: return "Bajando a toda velocidad ⚡"
        case ..<0.7: return "Ya mero… 🔥"
        case ..<0.95: return "Últimos detalles…"
        default: return "Guardando en tu iPhone…"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                icono
                Text(frase)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white)
                    .contentTransition(.opacity)
                    .animation(.easeInOut, value: frase)
                Spacer()
                Text(terminado ? "100%" : "\(Int(mostrado * 100))%")
                    .font(.system(size: 20, weight: .black, design: .rounded).monospacedDigit())
                    .foregroundStyle(LinearGradient(colors: [verde, cian], startPoint: .leading, endPoint: .trailing))
                    .contentTransition(.numericText())
                    .animation(.spring(response: 0.3), value: Int(mostrado * 100))
            }

            TimelineView(.animation) { contexto in
                let t = contexto.date.timeIntervalSinceReferenceDate
                GeometryReader { geo in
                    let ancho = geo.size.width
                    let lleno = max(alto, ancho * CGFloat(terminado ? 1 : mostrado))

                    ZStack(alignment: .leading) {
                        // Riel
                        Capsule()
                            .fill(Color.white.opacity(0.08))
                            .overlay(Capsule().stroke(Color.white.opacity(0.08), lineWidth: 1))

                        // Marcas de las 4 partes que se bajan a la vez
                        ForEach(1..<4) { i in
                            Rectangle()
                                .fill(Color.white.opacity(0.15))
                                .frame(width: 1.5, height: alto * 0.6)
                                .offset(x: ancho * CGFloat(i) / 4)
                        }

                        // Relleno con degradado que se mueve
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [verde, cian, verde],
                                    startPoint: UnitPoint(x: -1 + (t * 0.6).truncatingRemainder(dividingBy: 2), y: 0.5),
                                    endPoint: UnitPoint(x: 1 + (t * 0.6).truncatingRemainder(dividingBy: 2), y: 0.5)
                                )
                            )
                            .frame(width: lleno)
                            .overlay(alignment: .leading) {
                                // Brillo que corre por la barra
                                let pos = CGFloat((t * 0.9).truncatingRemainder(dividingBy: 1.4) - 0.2)
                                LinearGradient(colors: [.clear, .white.opacity(0.65), .clear],
                                               startPoint: .leading, endPoint: .trailing)
                                    .frame(width: 60)
                                    .offset(x: pos * lleno)
                                    .blendMode(.plusLighter)
                            }
                            .clipShape(Capsule())
                            .shadow(color: verde.opacity(0.9), radius: 10)
                            .shadow(color: cian.opacity(0.5), radius: 18)

                        // Chispas en la punta
                        if !terminado && mostrado > 0.01 {
                            ForEach(0..<7, id: \.self) { i in
                                let fase = (t * 1.6 + Double(i) / 7).truncatingRemainder(dividingBy: 1)
                                let angulo = Double(i) * 0.9 + t * 0.7
                                Circle()
                                    .fill(i.isMultiple(of: 2) ? cian : .white)
                                    .frame(width: CGFloat(4 * (1 - fase)) + 1, height: CGFloat(4 * (1 - fase)) + 1)
                                    .offset(
                                        x: lleno - 4 - CGFloat(fase * 22),
                                        y: CGFloat(sin(angulo) * fase * 14)
                                    )
                                    .opacity(1 - fase)
                                    .blur(radius: 0.3)
                            }

                            // Cabeza brillante
                            Circle()
                                .fill(.white)
                                .frame(width: alto + 4, height: alto + 4)
                                .shadow(color: .white, radius: 8)
                                .shadow(color: cian, radius: 14)
                                .scaleEffect(1 + 0.12 * sin(t * 8))
                                .offset(x: lleno - alto / 2 - 4)
                        }
                    }
                    .frame(height: alto)
                    .frame(maxHeight: .infinity)
                }
            }
            .frame(height: 30)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(Color.white.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(LinearGradient(colors: [verde.opacity(0.6), cian.opacity(0.2)],
                                               startPoint: .topLeading, endPoint: .bottomTrailing),
                                lineWidth: 1)
                )
        )
        .overlay { if explosion { Confeti(colores: [verde, cian, .white, .yellow]) } }
        .onAppear { avanzar(a: progreso) }
        .onChange(of: progreso) { nuevo in avanzar(a: nuevo) }
        .onChange(of: terminado) { listo in if listo { celebrar() } }
    }

    @ViewBuilder
    private var icono: some View {
        ZStack {
            Circle()
                .fill(verde.opacity(0.18))
                .frame(width: 32, height: 32)
            if terminado {
                Image(systemName: "checkmark")
                    .font(.system(size: 15, weight: .black))
                    .foregroundColor(verde)
                    .scaleEffect(palomita ? 1 : 0.2)
            } else {
                Image(systemName: "arrow.down")
                    .font(.system(size: 15, weight: .black))
                    .foregroundColor(verde)
                    .offset(y: flecha ? 3 : -3)
                    .animation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true), value: flecha)
                    .onAppear { flecha = true }
            }
        }
    }

    private func avanzar(a valor: Double) {
        withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) {
            mostrado = max(mostrado, min(valor, 1))
        }
    }

    private func celebrar() {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { mostrado = 1 }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.45)) { palomita = true }
        explosion = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { explosion = false }
    }
}

// MARK: Confeti de la explosión

private struct Confeti: View {
    let colores: [Color]
    @State private var inicio = Date()

    private struct Pieza {
        let angulo: Double
        let velocidad: Double
        let tamano: CGFloat
        let giro: Double
        let color: Int
    }

    private let piezas: [Pieza] = (0..<36).map { i in
        Pieza(angulo: Double(i) / 36 * .pi * 2 + Double.random(in: -0.2...0.2),
              velocidad: Double.random(in: 90...190),
              tamano: CGFloat.random(in: 4...8),
              giro: Double.random(in: -6...6),
              color: i)
    }

    var body: some View {
        TimelineView(.animation) { contexto in
            let t = contexto.date.timeIntervalSince(inicio)
            Canvas { ctx, size in
                let centro = CGPoint(x: size.width * 0.85, y: size.height * 0.35)
                for p in piezas {
                    let x = centro.x + CGFloat(cos(p.angulo) * p.velocidad * t)
                    let y = centro.y + CGFloat(sin(p.angulo) * p.velocidad * t + 220 * t * t)
                    let opacidad = max(0, 1 - t / 1.4)
                    var c = ctx
                    c.opacity = opacidad
                    c.translateBy(x: x, y: y)
                    c.rotate(by: .radians(p.giro * t))
                    let rect = CGRect(x: -p.tamano / 2, y: -p.tamano / 4, width: p.tamano, height: p.tamano / 2)
                    c.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(colores[p.color % colores.count]))
                }
            }
        }
        .allowsHitTesting(false)
        .onAppear { inicio = Date() }
    }
}
