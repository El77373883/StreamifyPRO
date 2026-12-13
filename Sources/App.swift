import SwiftUI
import UIKit
import UserNotifications

@main
struct StreamifyApp: App {
    @State private var mostrarIntro = true

    init() {
        // Revisa en segundo plano si hay canciones nuevas
        AvisosNuevas.registrar()
        UNUserNotificationCenter.current().delegate = DelegadoAvisos.compartido
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                InicioStreamify()

                if mostrarIntro {
                    IntroStreamify {
                        withAnimation(.easeInOut(duration: 0.45)) {
                            mostrarIntro = false
                        }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 1.08)))
                    .zIndex(1)
                }
            }
            .preferredColorScheme(.dark)
            .onAppear {
                SuscripcionRegalo.revisarVencimiento()
                CuentaStreamify.sincronizar()
            }
            .onReceive(
                NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
            ) { _ in
                SuscripcionRegalo.revisarVencimiento()
                CuentaStreamify.sincronizar()
            }
            .onReceive(
                NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)
            ) { _ in
                AvisosNuevas.programar()
            }
        }
    }
}

// MARK: - ANIMACIÓN DE ENTRADA

struct IntroStreamify: View {
    let alTerminar: () -> Void

    @State private var logoVisible = false
    @State private var textoVisible = false
    @State private var firmaVisible = false
    @State private var ondas = false
    @State private var barras = false

    private let verde = Color(red: 0.11, green: 0.84, blue: 0.38)

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            // Brillo verde de fondo
            RadialGradient(
                colors: [verde.opacity(0.35), .clear],
                center: .center,
                startRadius: 10,
                endRadius: logoVisible ? 420 : 80
            )
            .ignoresSafeArea()

            VStack(spacing: 22) {
                ZStack {
                    // Ondas que salen del logo
                    ForEach(0..<3) { i in
                        Circle()
                            .stroke(verde.opacity(0.5), lineWidth: 2)
                            .frame(width: 120, height: 120)
                            .scaleEffect(ondas ? 2.2 : 1)
                            .opacity(ondas ? 0 : 0.8)
                            .animation(
                                .easeOut(duration: 1.6)
                                    .repeatForever(autoreverses: false)
                                    .delay(Double(i) * 0.5),
                                value: ondas
                            )
                    }

                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [verde, Color(red: 0.05, green: 0.55, blue: 0.25)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 120, height: 120)
                        .shadow(color: verde.opacity(0.7), radius: 25)

                    // Barras de ecualizador
                    HStack(alignment: .center, spacing: 6) {
                        ForEach(0..<5) { i in
                            Capsule()
                                .fill(Color.black)
                                .frame(width: 8, height: barras ? alturas[i].1 : alturas[i].0)
                                .animation(
                                    .easeInOut(duration: 0.35 + Double(i) * 0.05)
                                        .repeatForever(autoreverses: true),
                                    value: barras
                                )
                        }
                    }
                }
                .scaleEffect(logoVisible ? 1 : 0.3)
                .opacity(logoVisible ? 1 : 0)

                Text("Streamify")
                    .font(.system(size: 40, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                    .tracking(textoVisible ? 1 : 12)
                    .opacity(textoVisible ? 1 : 0)
                    .offset(y: textoVisible ? 0 : 20)
            }

            VStack {
                Spacer()
                VStack(spacing: 4) {
                    Text("Hecho por")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.6))
                    Text("soyadrianyt001")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [verde, .white],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                }
                .opacity(firmaVisible ? 1 : 0)
                .offset(y: firmaVisible ? 0 : 15)
                .padding(.bottom, 50)
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.6)) {
                logoVisible = true
            }
            ondas = true
            barras = true
            withAnimation(.easeOut(duration: 0.7).delay(0.4)) {
                textoVisible = true
            }
            withAnimation(.easeOut(duration: 0.6).delay(0.9)) {
                firmaVisible = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) {
                alTerminar()
            }
        }
    }

    // (altura baja, altura alta) de cada barra
    private let alturas: [(CGFloat, CGFloat)] = [
        (14, 40), (24, 56), (10, 48), (28, 60), (12, 36)
    ]
}
