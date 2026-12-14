import SwiftUI

// MARK: - GÉNEROS

struct GeneroMusical: Identifiable, Hashable {
    let nombre: String
    let icono: String
    let colores: [Color]
    var id: String { nombre }

    static let todos: [GeneroMusical] = [
        GeneroMusical(nombre: "Regional Mexicano", icono: "guitars.fill",
                      colores: [Color(red: 0.11, green: 0.70, blue: 0.33), Color(red: 0.85, green: 0.20, blue: 0.20)]),
        GeneroMusical(nombre: "Trap Latino", icono: "flame.fill",
                      colores: [Color(red: 0.95, green: 0.35, blue: 0.10), Color(red: 0.55, green: 0.10, blue: 0.45)]),
        GeneroMusical(nombre: "Reggaetón", icono: "music.mic",
                      colores: [Color(red: 0.98, green: 0.75, blue: 0.10), Color(red: 0.95, green: 0.25, blue: 0.45)]),
        GeneroMusical(nombre: "Hip Hop", icono: "headphones",
                      colores: [Color(red: 0.25, green: 0.35, blue: 0.95), Color(red: 0.10, green: 0.10, blue: 0.30)]),
        GeneroMusical(nombre: "Phonk", icono: "car.side.fill",
                      colores: [Color(red: 0.55, green: 0.15, blue: 0.85), Color(red: 0.05, green: 0.05, blue: 0.10)]),
        GeneroMusical(nombre: "Electrónica", icono: "waveform",
                      colores: [Color(red: 0.05, green: 0.80, blue: 0.85), Color(red: 0.30, green: 0.20, blue: 0.90)]),
        GeneroMusical(nombre: "Pop", icono: "star.fill",
                      colores: [Color(red: 1.00, green: 0.40, blue: 0.70), Color(red: 0.60, green: 0.40, blue: 1.00)]),
        GeneroMusical(nombre: "Cumbia", icono: "figure.dance",
                      colores: [Color(red: 1.00, green: 0.55, blue: 0.10), Color(red: 0.10, green: 0.55, blue: 0.75)]),
        GeneroMusical(nombre: "Rock", icono: "bolt.fill",
                      colores: [Color(red: 0.75, green: 0.05, blue: 0.10), Color(red: 0.08, green: 0.08, blue: 0.08)])
    ]
}

// MARK: Sección en Inicio

struct GenerosInicioView: View {
    @ObservedObject var reproductor: Reproductor
    @ObservedObject var buscador: Buscador

    private let columnas = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    private var conCanciones: [(GeneroMusical, [Cancion])] {
        let catalogo = buscador.recomendaciones
        return GeneroMusical.todos.compactMap { g in
            let lista = catalogo.filter { $0.genero == g.nombre }
            return lista.isEmpty ? nil : (g, lista)
        }
    }

    var body: some View {
        if !conCanciones.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Explora por género")
                    .font(.title2.bold())
                    .padding(.horizontal)

                LazyVGrid(columns: columnas, spacing: 10) {
                    ForEach(conCanciones, id: \.0.id) { genero, canciones in
                        NavigationLink {
                            GeneroDetalleView(
                                genero: genero,
                                canciones: canciones,
                                reproductor: reproductor
                            )
                        } label: {
                            TarjetaGenero(genero: genero, cantidad: canciones.count,
                                          portada: canciones.first?.urlPortada)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
            }
        }
    }
}

struct TarjetaGenero: View {
    let genero: GeneroMusical
    let cantidad: Int
    let portada: String?

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: genero.colores, startPoint: .topLeading, endPoint: .bottomTrailing)

            // Portada inclinada en la esquina, como Spotify
            if let portada {
                PortadaCancion(url: portada)
                    .frame(width: 62, height: 62)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .shadow(color: .black.opacity(0.4), radius: 6)
                    .rotationEffect(.degrees(22))
                    .offset(x: 108, y: 34)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: genero.icono)
                    Text(genero.nombre)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                }
                .font(.headline.bold())
                .foregroundColor(.white)

                Text("\(cantidad) canciones")
                    .font(.caption.bold())
                    .foregroundColor(.white.opacity(0.8))
            }
            .padding(12)
        }
        .frame(height: 96)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: Pantalla del género

struct GeneroDetalleView: View {
    let genero: GeneroMusical
    let canciones: [Cancion]
    @ObservedObject var reproductor: Reproductor

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ZStack(alignment: .bottomLeading) {
                    LinearGradient(colors: genero.colores + [.black],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: 220)

                    VStack(alignment: .leading, spacing: 6) {
                        Image(systemName: genero.icono)
                            .font(.system(size: 40, weight: .bold))
                        Text(genero.nombre)
                            .font(.system(size: 34, weight: .heavy))
                        Text("\(canciones.count) canciones")
                            .foregroundColor(.white.opacity(0.75))
                    }
                    .foregroundColor(.white)
                    .padding()
                }

                HStack(spacing: 12) {
                    Button {
                        if reproductor.aleatorio { reproductor.alternarAleatorio() }
                        if let primera = canciones.first {
                            reproductor.reproducir(primera, de: canciones)
                        }
                    } label: {
                        Label("Reproducir", systemImage: "play.fill")
                            .font(.headline)
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.green)
                            .clipShape(Capsule())
                    }

                    Button {
                        let mezcla = canciones.shuffled()
                        if let primera = mezcla.first {
                            reproductor.reproducir(primera, de: mezcla)
                        }
                    } label: {
                        Label("Aleatorio", systemImage: "shuffle")
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color(white: 0.18))
                            .clipShape(Capsule())
                    }
                }
                .padding(.horizontal)

                ForEach(canciones) { cancion in
                    Button {
                        reproductor.tocar(cancion, de: canciones)
                    } label: {
                        FilaCancion(cancion: cancion, reproductor: reproductor)
                            .padding(.horizontal)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.bottom, 120)
        }
        .background(Color.black.ignoresSafeArea())
        .ignoresSafeArea(edges: .top)
    }
}
