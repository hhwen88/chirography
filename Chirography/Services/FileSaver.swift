import Foundation

enum FileSaver {
    static func temporaryFile(data: Data, name: String, fileExtension ext: String) throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("chirography-export", isDirectory: true)
        try FileManager.default.createDirectory(at: directory,
                                                withIntermediateDirectories: true,
                                                attributes: nil)
        let safeName = name.replacingOccurrences(of: "/", with: "_")
        let url = directory.appendingPathComponent("\(safeName).\(ext)")
        try data.write(to: url, options: .atomic)
        return url
    }
}
