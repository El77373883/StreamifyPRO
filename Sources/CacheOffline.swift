import SwiftUI
import UIKit
import CryptoKit
import ImageIO

// MARK: - GUARDADO SIN INTERNET
// Guarda en el iPhone las portadas y letras para que se vean sin conexión.

private func nombreArchivo(_ texto: String) -> String {
    SHA256.hash(data: Data(texto.utf8)).map { String(format: "%02x", $0) }.joined()
}

private func carpeta(_ nombre: String) -> URL {
    let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    let dir = base.appendingPathComponent(nombre, isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    // Que no se suba a iCloud
    var valores = URLResourceValues()
    valores.isExcludedFromBackup = true
    var d = dir
    try? d.setResourceValues(valores)
    return dir
}

// MARK: Portadas

final class ImagenesCache {
    static let compartido = ImagenesCache()

    private let memoria = NSCache<NSString, UIImage>()
    private let dir = carpeta("StreamifyPortadas")

    private init() {
        memoria.countLimit = 150
        memoria.totalCostLimit = 60 * 1024 * 1024 // máx ~60 MB en memoria
    }

    /// Abre la imagen ya reducida (600 px) para no gastar memoria de más
    private func reducida(_ data: Data) -> UIImage? {
        guard let fuente = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let opciones: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: 600
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(fuente, 0, opciones as CFDictionary) else {
            return UIImage(data: data)
        }
        return UIImage(cgImage: cg)
    }

    private func guardarEnMemoria(_ img: UIImage, _ url: String) {
        let costo = Int(img.size.width * img.size.height * img.scale * img.scale * 4)
        memoria.setObject(img, forKey: url as NSString, cost: costo)
    }

    private func archivo(_ url: String) -> URL {
        dir.appendingPathComponent(nombreArchivo(url))
    }

    /// Al instante (memoria o disco), sin internet
    func guardada(_ url: String) -> UIImage? {
        if let img = memoria.object(forKey: url as NSString) { return img }
        guard let data = try? Data(contentsOf: archivo(url)),
              let img = reducida(data) else { return nil }
        guardarEnMemoria(img, url)
        return img
    }

    /// Busca guardada y si no, la descarga y la guarda
    func imagen(_ url: String) async -> UIImage? {
        if let img = guardada(url) { return img }
        guard let u = URL(string: url), u.scheme?.hasPrefix("http") == true,
              let respuesta = try? await URLSession.shared.data(from: u),
              let img = reducida(respuesta.0) else { return nil }
        try? respuesta.0.write(to: archivo(url), options: .atomic)
        guardarEnMemoria(img, url)
        return img
    }
}

// MARK: Letras

enum LetrasCache {
    private static let dir = carpeta("StreamifyLetras")

    private static func archivo(_ clave: String) -> URL {
        dir.appendingPathComponent(nombreArchivo(clave) + ".txt")
    }

    static func leer(_ clave: String) -> String? {
        guard let txt = try? String(contentsOf: archivo(clave), encoding: .utf8),
              !txt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return txt
    }

    static func guardar(_ texto: String, clave: String) {
        guard !texto.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        try? texto.write(to: archivo(clave), atomically: true, encoding: .utf8)
    }
}

// MARK: Vista de portada que funciona sin internet

struct PortadaCacheada: View {
    let url: String

    @State private var imagen: UIImage?
    @State private var fallo = false

    init(url: String) {
        self.url = url
        _imagen = State(initialValue: ImagenesCache.compartido.guardada(url))
    }

    var body: some View {
        ZStack {
            if let imagen {
                Image(uiImage: imagen)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else if fallo {
                // Sin internet y sin foto guardada: portada de colores
                PortadaColores(clave: PortadaColor.prefijo + url)
            } else {
                Color(white: 0.15)
                ProgressView().tint(.green)
            }
        }
        .clipped()
        .task(id: url) {
            if let img = ImagenesCache.compartido.guardada(url) {
                imagen = img
                return
            }
            imagen = nil
            fallo = false
            if let img = await ImagenesCache.compartido.imagen(url) {
                imagen = img
            } else {
                fallo = true
            }
        }
    }
}
