import SwiftUI
import UIKit

// MARK: - COMPARTIR LETRA (como Spotify)

struct TarjetaLetra: View {
    let cancion: Cancion
    let portada: UIImage?
    let fondo: UIImage?
    let color: Color
    let lineas: [String]

    var body: some View {
        ZStack {
            Group {
                if let fondo {
                    Image(uiImage: fondo).resizable().aspectRatio(contentMode: .fill)
                } else {
                    color
                }
            }
            .frame(width: 360, height: 640)
            .clipped()

            LinearGradient(colors: [color.opacity(0.55), .black.opacity(0.75)],
                           startPoint: .top, endPoint: .bottom)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "music.note")
                        .font(.system(size: 16, weight: .bold))
                    Text("Streamify")
                        .font(.system(size: 18, weight: .heavy, design: .rounded))
                }
                .foregroundColor(.white)
                .padding(.top, 34)

                Spacer()

                VStack(alignment: .leading, spacing: 18) {
                    Image(systemName: "quote.opening")
                        .font(.system(size: 34, weight: .black))
                        .foregroundColor(.white.opacity(0.85))

                    Text(lineas.joined(separator: "\n"))
                        .font(.system(size: lineas.count > 4 ? 24 : 28, weight: .heavy))
                        .foregroundColor(.white)
                        .lineSpacing(6)
                        .minimumScaleFactor(0.5)
                        .shadow(color: .black.opacity(0.35), radius: 6)
                }

                Spacer()

                HStack(spacing: 12) {
                    Group {
                        if let portada {
                            Image(uiImage: portada).resizable().aspectRatio(contentMode: .fill)
                        } else if cancion.urlPortada.hasPrefix(PortadaColor.prefijo) {
                            PortadaColores(clave: cancion.urlPortada)
                        } else {
                            Color.white.opacity(0.2)
                        }
                    }
                    .frame(width: 54, height: 54)
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(cancion.titulo)
                            .font(.system(size: 17, weight: .bold))
                            .lineLimit(1)
                        Text(cancion.artista)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white.opacity(0.75))
                            .lineLimit(1)
                    }
                    .foregroundColor(.white)
                }
                .padding(.bottom, 40)
            }
            .padding(.horizontal, 28)
        }
        .frame(width: 360, height: 640)
        .background(Color.black)
        .clipped()
    }
}

struct CompartirLetraView: View {
    let cancion: Cancion
    let lineas: [String]

    @Environment(\.dismiss) private var dismiss
    @State private var elegidas: [Int] = []
    @State private var portada: UIImage?
    @State private var fondo: UIImage?
    @State private var color: Color = .green
    @State private var imagen: UIImage?

    private let verde = Color(red: 0.11, green: 0.84, blue: 0.38)
    private let maximo = 6

    private var lineasLimpias: [String] {
        lineas.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private var textoElegido: [String] {
        elegidas.sorted().map { lineasLimpias[$0] }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let imagen, !elegidas.isEmpty {
                    Image(uiImage: imagen)
                        .resizable()
                        .scaledToFit()
                        .frame(height: 260)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .padding(.vertical, 12)

                    ShareLink(
                        item: Image(uiImage: imagen),
                        preview: SharePreview(cancion.titulo, image: Image(uiImage: imagen))
                    ) {
                        Label("Compartir", systemImage: "square.and.arrow.up")
                            .font(.headline)
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(verde)
                            .clipShape(Capsule())
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 10)
                } else {
                    Text("Toca las frases que quieras compartir (hasta \(maximo))")
                        .font(.subheadline)
                        .foregroundColor(.gray)
                        .padding()
                }

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(lineasLimpias.enumerated()), id: \.offset) { i, linea in
                            Button {
                                alternar(i)
                            } label: {
                                Text(linea)
                                    .font(.system(size: 19, weight: .bold))
                                    .foregroundColor(elegidas.contains(i) ? .black : .white)
                                    .multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .background(elegidas.contains(i) ? Color.white : Color.white.opacity(0.06))
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 30)
                }
            }
            .background(
                LinearGradient(colors: [color.opacity(0.6), .black], startPoint: .top, endPoint: .center)
                    .ignoresSafeArea()
            )
            .navigationTitle("Compartir letra")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { dismiss() }.foregroundColor(.white)
                }
            }
        }
        .preferredColorScheme(.dark)
        .task { await preparar() }
    }

    private func alternar(_ i: Int) {
        if let pos = elegidas.firstIndex(of: i) {
            elegidas.remove(at: pos)
        } else if elegidas.count < maximo {
            elegidas.append(i)
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        dibujar()
    }

    @MainActor
    private func dibujar() {
        guard !elegidas.isEmpty else { imagen = nil; return }
        let r = ImageRenderer(content: TarjetaLetra(
            cancion: cancion, portada: portada, fondo: fondo, color: color, lineas: textoElegido
        ))
        r.scale = 3
        imagen = r.uiImage
    }

    private func preparar() async {
        if !cancion.urlPortada.hasPrefix(PortadaColor.prefijo) {
            portada = await ImagenesCache.compartido.imagen(cancion.urlPortada)
        }
        await MainActor.run {
            fondo = PreparadorTarjeta.fondo(cancion: cancion, portada: portada)
            color = PreparadorTarjeta.colores(de: portada).first ?? verde
            dibujar()
        }
    }
}
