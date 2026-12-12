import SwiftUI
import UIKit

// MARK: - TARJETA PARA COMPARTIR UNA CANCIÓN (estilo historia)

struct TarjetaCancionCompartir: View {
    let cancion: Cancion
    let portada: UIImage?

    private let verde = Color(red: 0.11, green: 0.84, blue: 0.38)

    var body: some View {
        ZStack {
            // Fondo: la misma portada, borrosa y oscura
            fondoPortada
                .frame(width: 360, height: 640)
                .blur(radius: 40)
                .scaleEffect(1.3)
                .clipped()

            LinearGradient(
                colors: [.black.opacity(0.15), .black.opacity(0.55), .black.opacity(0.9)],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "music.note")
                        .font(.system(size: 18, weight: .bold))
                    Text("Streamify")
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                    Spacer()
                }
                .foregroundColor(.white)
                .padding(.horizontal, 28)
                .padding(.top, 34)

                Spacer()

                portadaGrande
                    .frame(width: 270, height: 270)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .shadow(color: .black.opacity(0.6), radius: 25, y: 12)

                VStack(spacing: 8) {
                    Text(cancion.titulo)
                        .font(.system(size: 28, weight: .heavy))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)

                    Text(cancion.artista)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white.opacity(0.75))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                }
                .padding(.horizontal, 28)
                .padding(.top, 26)

                // Barritas decorativas, como si estuviera sonando
                HStack(alignment: .center, spacing: 4) {
                    ForEach(0..<24) { i in
                        Capsule()
                            .fill(i < 9 ? verde : Color.white.opacity(0.35))
                            .frame(width: 4, height: CGFloat([10, 18, 26, 14, 30, 22, 12, 28, 20, 16][i % 10]))
                    }
                }
                .frame(height: 32)
                .padding(.top, 22)

                Spacer()

                HStack(spacing: 8) {
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 22))
                        .foregroundColor(verde)
                    Text("Escúchala en Streamify")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(Color.white.opacity(0.12))
                .clipShape(Capsule())
                .padding(.bottom, 40)
            }
        }
        .frame(width: 360, height: 640)
        .background(Color.black)
    }

    @ViewBuilder
    private var portadaGrande: some View {
        if let portada {
            Image(uiImage: portada)
                .resizable()
                .aspectRatio(contentMode: .fill)
        } else if cancion.urlPortada.hasPrefix(PortadaColor.prefijo) {
            PortadaColores(clave: cancion.urlPortada)
        } else {
            ZStack {
                Color(white: 0.2)
                Image(systemName: "music.note")
                    .font(.system(size: 80))
                    .foregroundColor(verde)
            }
        }
    }

    @ViewBuilder
    private var fondoPortada: some View {
        if let portada {
            Image(uiImage: portada)
                .resizable()
                .aspectRatio(contentMode: .fill)
        } else if cancion.urlPortada.hasPrefix(PortadaColor.prefijo) {
            PortadaColores(clave: cancion.urlPortada)
        } else {
            LinearGradient(
                colors: [verde, Color(red: 0.55, green: 0.35, blue: 0.95)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }
}

// MARK: - PANTALLA PARA COMPARTIR

struct CompartirCancionView: View {
    let cancion: Cancion
    @Environment(\.dismiss) private var dismiss

    @State private var imagen: UIImage?

    private let verde = Color(red: 0.11, green: 0.84, blue: 0.38)

    var body: some View {
        NavigationStack {
            VStack(spacing: 22) {
                Group {
                    if let imagen {
                        Image(uiImage: imagen)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 18))
                            .shadow(color: .black.opacity(0.5), radius: 18)
                    } else {
                        RoundedRectangle(cornerRadius: 18)
                            .fill(Color(white: 0.12))
                            .aspectRatio(9 / 16, contentMode: .fit)
                            .overlay { ProgressView().tint(verde) }
                    }
                }
                .frame(maxHeight: 460)
                .padding(.top, 10)

                if let imagen {
                    ShareLink(
                        item: Image(uiImage: imagen),
                        message: Text("🎵 \(cancion.titulo) — \(cancion.artista). Escúchala en Streamify"),
                        preview: SharePreview(cancion.titulo, image: Image(uiImage: imagen))
                    ) {
                        Label("Compartir", systemImage: "square.and.arrow.up")
                            .font(.headline)
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(verde)
                            .clipShape(Capsule())
                    }
                }

                Text("Mándala por WhatsApp o súbela a tus historias de Instagram.")
                    .font(.caption)
                    .foregroundColor(.gray)
                    .multilineTextAlignment(.center)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24)
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("Compartir canción")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { dismiss() }
                        .foregroundColor(verde)
                }
            }
        }
        .preferredColorScheme(.dark)
        .task { await generar() }
    }

    private func generar() async {
        var portada: UIImage?
        if !cancion.urlPortada.hasPrefix(PortadaColor.prefijo),
           let url = URL(string: cancion.urlPortada),
           let respuesta = try? await URLSession.shared.data(from: url) {
            portada = UIImage(data: respuesta.0)
        }
        await MainActor.run {
            let renderer = ImageRenderer(
                content: TarjetaCancionCompartir(cancion: cancion, portada: portada)
            )
            renderer.scale = 3
            imagen = renderer.uiImage
        }
    }
}
