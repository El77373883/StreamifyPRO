import SwiftUI

// MARK: - TOP STREAMIFY (lo más escuchado por todos los usuarios)

struct TopStreamifyView: View {
    @ObservedObject var reproductor: Reproductor
    @ObservedObject var buscador: Buscador

    private var canciones: [Cancion] { buscador.top.map { $0.cancion } }

    var body: some View {
        if !buscador.top.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("🔥 Top Streamify")
                        .font(.title2.bold())
                    Spacer()
                    NavigationLink {
                        TopStreamifyLista(reproductor: reproductor, buscador: buscador)
                    } label: {
                        Text("Ver todo")
                            .font(.subheadline.bold())
                            .foregroundColor(.green)
                    }
                }
                .padding(.horizontal)

                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 14) {
                        ForEach(Array(buscador.top.prefix(10).enumerated()), id: \.offset) { i, fila in
                            Button {
                                reproductor.reproducir(fila.cancion, de: canciones)
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    ZStack(alignment: .bottomLeading) {
                                        PortadaCancion(url: fila.cancion.urlPortada)
                                            .frame(width: 140, height: 140)
                                            .clipShape(RoundedRectangle(cornerRadius: 10))
                                        Text("\(i + 1)")
                                            .font(.system(size: 44, weight: .black))
                                            .foregroundColor(.white)
                                            .shadow(color: .black.opacity(0.8), radius: 4)
                                            .padding(.leading, 8)
                                            .offset(y: 8)
                                    }
                                    Text(fila.cancion.titulo)
                                        .font(.subheadline.bold())
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                    Text(fila.cancion.artista)
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                        .lineLimit(1)
                                }
                                .frame(width: 140)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal)
                }
            }
        }
    }
}

struct TopStreamifyLista: View {
    @ObservedObject var reproductor: Reproductor
    @ObservedObject var buscador: Buscador

    private var canciones: [Cancion] { buscador.top.map { $0.cancion } }

    var body: some View {
        List {
            Section {
                Button {
                    if let primera = canciones.first {
                        reproductor.reproducir(primera, de: canciones)
                    }
                } label: {
                    Label("Reproducir el Top", systemImage: "play.fill")
                        .font(.headline)
                        .foregroundColor(.green)
                }
            } footer: {
                Text("Lo más escuchado por todos en Streamify los últimos 7 días.")
            }

            ForEach(Array(buscador.top.enumerated()), id: \.offset) { i, fila in
                Button {
                    reproductor.reproducir(fila.cancion, de: canciones)
                } label: {
                    HStack(spacing: 12) {
                        Text("\(i + 1)")
                            .font(.headline.monospacedDigit())
                            .foregroundColor(i < 3 ? .green : .gray)
                            .frame(width: 28)
                        PortadaCancion(url: fila.cancion.urlPortada)
                            .frame(width: 48, height: 48)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(fila.cancion.titulo)
                                .foregroundColor(reproductor.cancionActual?.clave == fila.cancion.clave ? .green : .white)
                                .lineLimit(1)
                            Text(fila.cancion.artista)
                                .font(.caption)
                                .foregroundColor(.gray)
                                .lineLimit(1)
                        }
                        Spacer()
                        Text("\(fila.veces) ▶︎")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .navigationTitle("🔥 Top Streamify")
        .preferredColorScheme(.dark)
        .refreshable { buscador.cargarTop() }
    }
}
