// Lo-Bit — pixel-art music client for Subsonic/OpenSubsonic servers
// Based on Cassette by Mathieu Dubart — https://github.com/CassetteLab/cassette
// Licensed under the Mozilla Public License 2.0.
// See LICENSE file in the project root for full license information.

import Compression
import CoreText
import Foundation

/// Errors thrown while validating, installing or removing a `.lobittheme` theme pack.
nonisolated enum ThemePackError: Error, Equatable, Sendable, LocalizedError {
    case unreadableFile
    case fileTooLarge
    case invalidArchive(String)
    case unsafeEntryPath(String)
    case missingManifest
    case invalidManifest(String)
    case missingPaletteToken(String)
    case invalidPalette
    case unsupportedFormat(Int)
    case invalidID
    case reservedID(String)
    case unsafePath(String)
    case missingFont(String)
    case fontRegistrationFailed(String)
    case imageTooLarge(String)
    case installFailed(String)
    case removeFailed(String)

    var errorDescription: String? {
        switch self {
        case .unreadableFile:
            return "The selected file could not be read."
        case .fileTooLarge:
            return "The theme pack is too large."
        case .invalidArchive(let reason):
            return "The theme pack is not valid: \(reason)"
        case .unsafeEntryPath(let path):
            return "The theme pack contains an unsafe file path: \(path)"
        case .missingManifest:
            return "The theme pack is missing theme.json."
        case .invalidManifest(let reason):
            return "theme.json is not valid: \(reason)"
        case .missingPaletteToken(let token):
            return "theme.json is missing the palette token \"\(token)\"."
        case .invalidPalette:
            return "theme.json has an invalid palette colour (expected #rrggbb)."
        case .unsupportedFormat(let format):
            return "Theme pack format \(format) is not supported (only format 1 is supported)."
        case .invalidID:
            return "theme.json has an invalid theme id."
        case .reservedID(let id):
            return "The theme id \"\(id)\" is reserved for the built-in theme."
        case .unsafePath(let path):
            return "theme.json references an unsafe font path: \(path)"
        case .missingFont(let path):
            return "The theme pack is missing the font file \(path)."
        case .fontRegistrationFailed(let name):
            return "The font \"\(name)\" could not be registered."
        case .imageTooLarge(let path):
            return "The image \(path) exceeds the allowed size."
        case .installFailed(let reason):
            return "The theme pack could not be installed: \(reason)"
        case .removeFailed(let reason):
            return "The theme pack could not be removed: \(reason)"
        }
    }
}

private nonisolated struct ThemePackArchiveEntry: Sendable {
    let path: String
    let method: UInt16
    let crc32: UInt32
    let compressedSize: Int
    let uncompressedSize: Int
    let localHeaderOffset: Int
    let isDirectory: Bool
}

private nonisolated struct ThemePackArchiveContents: Sendable {
    let manifest: ThemeManifest
    let files: [String: [UInt8]]
}

/// Reads `.lobittheme` theme packs (ZIP archives with stored or deflate entries) and installs
/// them under `Application Support/Lo-Bit/Themes/<id>/`.
nonisolated struct ThemePackImporter: Sendable {
    /// Largest `.lobittheme` file accepted, in bytes.
    static let maxArchiveBytes = 16 * 1024 * 1024
    /// Largest number of entries accepted in one archive.
    static let maxEntryCount = 256
    /// Largest total unpacked size accepted for a pack.
    static let maxTotalUncompressedBytes = 32 * 1024 * 1024
    /// Largest `theme.json` accepted.
    static let maxManifestBytes = 128 * 1024
    /// Largest font file accepted.
    static let maxFontBytes = 8 * 1024 * 1024
    /// Largest image file accepted.
    static let maxImageBytes = 1024 * 1024
    /// Largest image width or height accepted, in pixels.
    static let maxImageDimension = 2048

    private static let alreadyRegisteredFontErrorCode = 105
    private static let crcTable: [UInt32] = (0..<256).map { index in
        var value = UInt32(index)
        for _ in 0..<8 {
            if (value & 1) == 1 {
                value = 0xEDB8_8320 ^ (value >> 1)
            } else {
                value >>= 1
            }
        }
        return value
    }

    // MARK: - Public API

    /// Validates a `.lobittheme` archive held in memory (ZIP structure, manifest, palette, font
    /// path and images) without registering fonts or writing to disk. Used by `importPack(from:)`
    /// and by the validation tests.
    @discardableResult
    func validate(data: Data) throws -> ThemeManifest {
        let contents = try Self.parseArchive(data)
        return contents.manifest
    }

    /// Imports a `.lobittheme` pack picked with `.fileImporter`, installs it under
    /// `Application Support/Lo-Bit/Themes/<id>/` and returns the installed theme.
    @discardableResult
    func importPack(from url: URL) throws -> PixelTheme {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }

        if let values = try? url.resourceValues(forKeys: [.fileSizeKey]),
           let size = values.fileSize,
           size > Self.maxArchiveBytes {
            throw ThemePackError.fileTooLarge
        }

        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw ThemePackError.unreadableFile
        }

        let contents = try Self.parseArchive(data)
        try Self.install(contents)
        return contents.manifest.makeTheme()
    }

    /// Loads every valid installed pack from `Application Support/Lo-Bit/Themes/`. Registers
    /// the pack fonts for this process; invalid folders are skipped.
    func installedPackThemes() -> [PixelTheme] {
        let fileManager = FileManager.default
        guard let themesDirectory = try? Self.themesDirectoryURL(),
              let folders = try? fileManager.contentsOfDirectory(
                  at: themesDirectory,
                  includingPropertiesForKeys: [.isDirectoryKey],
                  options: [.skipsHiddenFiles]
              )
        else { return [] }

        var themes: [PixelTheme] = []
        for folder in folders {
            let folderID = folder.lastPathComponent
            guard Self.isValidThemeID(folderID),
                  folderID != PixelTheme.holographicNight.id,
                  let values = try? folder.resourceValues(forKeys: [.isDirectoryKey]),
                  values.isDirectory == true
            else { continue }

            let manifestURL = folder.appendingPathComponent("theme.json", isDirectory: false)
            guard let data = try? Data(contentsOf: manifestURL),
                  data.count <= Self.maxManifestBytes,
                  let manifest = try? ThemeManifest.decode(data),
                  manifest.id == folderID,
                  manifest.id != PixelTheme.holographicNight.id
            else { continue }

            if let font = manifest.font {
                let fontURL = Self.fileURL(in: folder, relativePath: font.file)
                guard fileManager.fileExists(atPath: fontURL.path) else { continue }
                do {
                    try Self.registerFont(at: fontURL)
                } catch {
                    continue
                }
            }
            themes.append(manifest.makeTheme())
        }

        return themes.sorted { lhs, rhs in
            let order = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
            if order == .orderedSame { return lhs.id < rhs.id }
            return order == .orderedAscending
        }
    }

    /// Removes an installed pack folder. The built-in theme cannot be removed.
    func remove(id: String) throws {
        guard Self.isValidThemeID(id) else { throw ThemePackError.invalidID }
        guard id != PixelTheme.holographicNight.id else { throw ThemePackError.reservedID(id) }

        let themesDirectory: URL
        do {
            themesDirectory = try Self.themesDirectoryURL()
        } catch {
            throw ThemePackError.removeFailed("Application Support is not available")
        }

        let folder = themesDirectory.appendingPathComponent(id, isDirectory: true)
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        do {
            try FileManager.default.removeItem(at: folder)
        } catch {
            throw ThemePackError.removeFailed("could not delete the pack files")
        }
    }

    // MARK: - Archive validation

    private static func parseArchive(_ data: Data) throws -> ThemePackArchiveContents {
        guard data.count <= maxArchiveBytes else { throw ThemePackError.fileTooLarge }
        let bytes = [UInt8](data)
        let entries = try readEntries(from: bytes)

        for entry in entries where !entry.isDirectory {
            try validateCategory(of: entry.path)
            try validateDeclaredSize(of: entry)
        }

        var files: [String: [UInt8]] = [:]
        for entry in entries where !entry.isDirectory {
            if files[entry.path] != nil {
                throw ThemePackError.invalidArchive("duplicate file \"\(entry.path)\"")
            }
            files[entry.path] = try extract(entry, from: bytes)
        }

        guard let manifestBytes = files["theme.json"] else {
            throw ThemePackError.missingManifest
        }

        let manifest: ThemeManifest
        do {
            manifest = try ThemeManifest.decode(Data(manifestBytes))
        } catch let error as ThemeManifestError {
            throw mapManifestError(error)
        } catch let error as DecodingError {
            throw mapDecodingError(error)
        } catch {
            throw ThemePackError.invalidManifest("could not be decoded")
        }

        guard manifest.id != PixelTheme.holographicNight.id else {
            throw ThemePackError.reservedID(manifest.id)
        }

        if let font = manifest.font {
            guard let fontBytes = files[font.file] else {
                throw ThemePackError.missingFont(font.file)
            }
            guard fontBytes.count <= maxFontBytes else {
                throw ThemePackError.invalidArchive("font file \"\(font.file)\" is too large")
            }
            guard isValidPostScriptName(font.postScriptName) else {
                throw ThemePackError.invalidManifest("invalid font postScriptName")
            }
        }

        for (path, payload) in files where path.hasPrefix("images/") {
            try validateImage(path: path, bytes: payload)
        }

        return ThemePackArchiveContents(manifest: manifest, files: files)
    }

    private static func mapManifestError(_ error: ThemeManifestError) -> ThemePackError {
        switch error {
        case .unsupportedFormat(let format):
            return .unsupportedFormat(format)
        case .invalidPalette:
            return .invalidPalette
        case .invalidID:
            return .invalidID
        case .unsafePath(let path):
            return .unsafePath(path)
        }
    }

    private static func mapDecodingError(_ error: DecodingError) -> ThemePackError {
        switch error {
        case .keyNotFound(let key, let context):
            if context.codingPath.contains(where: { $0.stringValue == "palette" }) {
                return .missingPaletteToken(key.stringValue)
            }
            let path = (context.codingPath.map { $0.stringValue } + [key.stringValue])
                .joined(separator: ".")
            return .invalidManifest("missing field \(path)")
        case .typeMismatch(_, let context),
             .valueNotFound(_, let context),
             .dataCorrupted(let context):
            if context.codingPath.contains(where: { $0.stringValue == "palette" }) {
                return .invalidPalette
            }
            let path = context.codingPath.map { $0.stringValue }.joined(separator: ".")
            if path.isEmpty {
                return .invalidManifest("the file is not valid JSON")
            }
            return .invalidManifest("invalid value at \(path)")
        }
    }

    private static func validateCategory(of path: String) throws {
        if path == "theme.json" { return }

        if path.hasPrefix("fonts/") {
            let name = String(path.dropFirst("fonts/".count))
            let lowercased = name.lowercased()
            guard name.count > 4,
                  lowercased.hasSuffix(".ttf") || lowercased.hasSuffix(".otf")
            else {
                throw ThemePackError.invalidArchive("font files must be .ttf or .otf files")
            }
            return
        }

        if path.hasPrefix("images/") {
            let name = String(path.dropFirst("images/".count))
            guard name.count > 4, name.lowercased().hasSuffix(".png") else {
                throw ThemePackError.invalidArchive("images must be PNG files")
            }
            return
        }

        throw ThemePackError.invalidArchive("unexpected file \"\(path)\"")
    }

    private static func validateDeclaredSize(of entry: ThemePackArchiveEntry) throws {
        if entry.path == "theme.json" {
            guard entry.uncompressedSize <= maxManifestBytes else {
                throw ThemePackError.invalidArchive("theme.json is too large")
            }
        } else if entry.path.hasPrefix("fonts/") {
            guard entry.uncompressedSize <= maxFontBytes else {
                throw ThemePackError.invalidArchive("font file \"\(entry.path)\" is too large")
            }
        } else if entry.path.hasPrefix("images/") {
            guard entry.uncompressedSize <= maxImageBytes else {
                throw ThemePackError.imageTooLarge(entry.path)
            }
        }
    }

    private static func isValidPostScriptName(_ name: String) -> Bool {
        guard !name.isEmpty, name.count <= 128 else { return false }
        return name.unicodeScalars.allSatisfy { $0.value >= 0x20 && $0.value != 0x7F }
    }

    private static func validateImage(path: String, bytes: [UInt8]) throws {
        guard bytes.count <= maxImageBytes else {
            throw ThemePackError.imageTooLarge(path)
        }
        let signature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
        guard bytes.count >= 24, Array(bytes.prefix(8)) == signature else {
            throw ThemePackError.invalidArchive("image \"\(path)\" is not a valid PNG file")
        }
        // The first PNG chunk must be IHDR (13 bytes): width and height are big-endian at 16 and 20.
        guard readUInt32BE(bytes, at: 8) == 13,
              bytes[12] == 0x49, bytes[13] == 0x48,
              bytes[14] == 0x44, bytes[15] == 0x52
        else {
            throw ThemePackError.invalidArchive("image \"\(path)\" has no valid PNG header")
        }
        guard let width = readUInt32BE(bytes, at: 16),
              let height = readUInt32BE(bytes, at: 20),
              width > 0, height > 0
        else {
            throw ThemePackError.invalidArchive("image \"\(path)\" has invalid dimensions")
        }
        guard width <= UInt32(maxImageDimension), height <= UInt32(maxImageDimension) else {
            throw ThemePackError.imageTooLarge(path)
        }
    }

    private static func isValidThemeID(_ id: String) -> Bool {
        guard !id.isEmpty, id.count <= 40 else { return false }
        for scalar in id.unicodeScalars {
            switch scalar.value {
            case 0x61...0x7A, 0x30...0x39, 0x2D:
                continue
            default:
                return false
            }
        }
        return true
    }

    // MARK: - ZIP reader (stored + deflate, single volume)

    private static func readEntries(from bytes: [UInt8]) throws -> [ThemePackArchiveEntry] {
        guard bytes.count >= 22 else {
            throw ThemePackError.invalidArchive("the file is too small to be a ZIP archive")
        }

        let minimumEOCD = max(0, bytes.count - 22 - Int(UInt16.max))
        var eocdOffset: Int?
        var cursor = bytes.count - 22
        while cursor >= minimumEOCD {
            if readUInt32LE(bytes, at: cursor) == 0x0605_4B50,
               let commentLength = readUInt16LE(bytes, at: cursor + 20),
               cursor + 22 + Int(commentLength) == bytes.count {
                eocdOffset = cursor
                break
            }
            cursor -= 1
        }

        guard let eocdOffset,
              let diskNumber = readUInt16LE(bytes, at: eocdOffset + 4),
              let centralDirectoryDisk = readUInt16LE(bytes, at: eocdOffset + 6),
              let entriesOnDisk = readUInt16LE(bytes, at: eocdOffset + 8),
              let totalEntries = readUInt16LE(bytes, at: eocdOffset + 10),
              let centralDirectorySize = readUInt32LE(bytes, at: eocdOffset + 12),
              let centralDirectoryOffset = readUInt32LE(bytes, at: eocdOffset + 16)
        else {
            throw ThemePackError.invalidArchive("the ZIP end record is missing")
        }

        guard diskNumber == 0, centralDirectoryDisk == 0, entriesOnDisk == totalEntries else {
            throw ThemePackError.invalidArchive("multi-volume ZIP archives are not supported")
        }
        guard totalEntries != UInt16.max,
              centralDirectorySize != UInt32.max,
              centralDirectoryOffset != UInt32.max
        else {
            throw ThemePackError.invalidArchive("ZIP64 archives are not supported")
        }
        guard totalEntries > 0 else {
            throw ThemePackError.missingManifest
        }
        guard Int(totalEntries) <= maxEntryCount else {
            throw ThemePackError.invalidArchive("too many files in the archive")
        }

        let directoryStart = Int(centralDirectoryOffset)
        let directorySize = Int(centralDirectorySize)
        guard directoryStart <= bytes.count,
              directoryStart + directorySize <= bytes.count
        else {
            throw ThemePackError.invalidArchive("the ZIP central directory is out of range")
        }

        var entries: [ThemePackArchiveEntry] = []
        var seenPaths = Set<String>()
        var totalUncompressed = 0
        var offset = directoryStart

        for _ in 0..<Int(totalEntries) {
            guard offset + 46 <= bytes.count,
                  readUInt32LE(bytes, at: offset) == 0x0201_4B50,
                  let flags = readUInt16LE(bytes, at: offset + 8),
                  let method = readUInt16LE(bytes, at: offset + 10),
                  let checksum = readUInt32LE(bytes, at: offset + 16),
                  let compressedSize = readUInt32LE(bytes, at: offset + 20),
                  let uncompressedSize = readUInt32LE(bytes, at: offset + 24),
                  let nameLength = readUInt16LE(bytes, at: offset + 28),
                  let extraLength = readUInt16LE(bytes, at: offset + 30),
                  let commentLength = readUInt16LE(bytes, at: offset + 32),
                  let diskStart = readUInt16LE(bytes, at: offset + 34),
                  let localHeaderOffset = readUInt32LE(bytes, at: offset + 42)
            else {
                throw ThemePackError.invalidArchive("the ZIP central directory is corrupted")
            }

            let nameStart = offset + 46
            let recordEnd = nameStart + Int(nameLength) + Int(extraLength) + Int(commentLength)
            guard recordEnd <= bytes.count else {
                throw ThemePackError.invalidArchive("the ZIP central directory is corrupted")
            }
            guard diskStart == 0 else {
                throw ThemePackError.invalidArchive("multi-volume ZIP archives are not supported")
            }
            guard compressedSize != UInt32.max,
                  uncompressedSize != UInt32.max,
                  localHeaderOffset != UInt32.max
            else {
                throw ThemePackError.invalidArchive("ZIP64 archives are not supported")
            }
            if flags & 0x0001 != 0 {
                throw ThemePackError.invalidArchive("encrypted entries are not supported")
            }
            guard method == 0 || method == 8 else {
                throw ThemePackError.invalidArchive("unsupported compression method")
            }

            let nameBytes = Array(bytes[nameStart..<(nameStart + Int(nameLength))])
            guard let rawName = String(bytes: nameBytes, encoding: .utf8), !rawName.isEmpty else {
                throw ThemePackError.invalidArchive("an entry has an invalid name")
            }
            let isDirectory = rawName.hasSuffix("/")
            let path = isDirectory ? String(rawName.dropLast()) : rawName
            guard isSafeEntryPath(path) else {
                throw ThemePackError.unsafeEntryPath(rawName)
            }
            guard seenPaths.insert(rawName).inserted else {
                throw ThemePackError.invalidArchive("duplicate entry \"\(rawName)\"")
            }

            let uncompressed = Int(uncompressedSize)
            totalUncompressed += uncompressed
            guard totalUncompressed <= maxTotalUncompressedBytes else {
                throw ThemePackError.invalidArchive("the archive is too large when unpacked")
            }

            entries.append(
                ThemePackArchiveEntry(
                    path: path,
                    method: method,
                    crc32: checksum,
                    compressedSize: Int(compressedSize),
                    uncompressedSize: uncompressed,
                    localHeaderOffset: Int(localHeaderOffset),
                    isDirectory: isDirectory
                )
            )
            offset = recordEnd
        }

        return entries
    }

    private static func isSafeEntryPath(_ path: String) -> Bool {
        guard !path.isEmpty, path.utf8.count <= 512 else { return false }
        guard !path.hasPrefix("/"), !path.hasPrefix("\\") else { return false }
        guard !path.contains("\\"), !path.contains("\0") else { return false }

        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        for component in components {
            let part = String(component)
            if part.isEmpty || part == "." || part == ".." {
                return false
            }
            if part.contains(":") {
                return false
            }
            if part.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F }) {
                return false
            }
        }
        return true
    }

    private static func extract(
        _ entry: ThemePackArchiveEntry,
        from bytes: [UInt8]
    ) throws -> [UInt8] {
        let localOffset = entry.localHeaderOffset
        guard localOffset >= 0, localOffset + 30 <= bytes.count,
              readUInt32LE(bytes, at: localOffset) == 0x0403_4B50
        else {
            throw ThemePackError.invalidArchive("the local header for \"\(entry.path)\" is missing")
        }
        guard let localFlags = readUInt16LE(bytes, at: localOffset + 6),
              let localMethod = readUInt16LE(bytes, at: localOffset + 8),
              let localNameLength = readUInt16LE(bytes, at: localOffset + 26),
              let localExtraLength = readUInt16LE(bytes, at: localOffset + 28)
        else {
            throw ThemePackError.invalidArchive("the local header for \"\(entry.path)\" is corrupted")
        }
        if localFlags & 0x0001 != 0 {
            throw ThemePackError.invalidArchive("encrypted entries are not supported")
        }
        guard localMethod == entry.method else {
            throw ThemePackError.invalidArchive("compression method mismatch for \"\(entry.path)\"")
        }

        let nameStart = localOffset + 30
        let nameEnd = nameStart + Int(localNameLength)
        let dataStart = nameEnd + Int(localExtraLength)
        let dataEnd = dataStart + entry.compressedSize
        guard nameEnd <= bytes.count,
              dataStart <= bytes.count,
              dataEnd <= bytes.count,
              dataStart <= dataEnd
        else {
            throw ThemePackError.invalidArchive("the data for \"\(entry.path)\" is out of range")
        }

        let compressed = Array(bytes[dataStart..<dataEnd])
        let output: [UInt8]
        if entry.method == 0 {
            guard entry.compressedSize == entry.uncompressedSize else {
                throw ThemePackError.invalidArchive("stored entry \"\(entry.path)\" has mismatched sizes")
            }
            output = compressed
        } else {
            output = try inflate(compressed, expectedSize: entry.uncompressedSize, path: entry.path)
        }

        guard output.count == entry.uncompressedSize else {
            throw ThemePackError.invalidArchive("unexpected size for \"\(entry.path)\"")
        }
        guard crc32(output) == entry.crc32 else {
            throw ThemePackError.invalidArchive("checksum mismatch for \"\(entry.path)\"")
        }
        return output
    }

    private static func inflate(
        _ compressed: [UInt8],
        expectedSize: Int,
        path: String
    ) throws -> [UInt8] {
        if expectedSize == 0 {
            var probe = [UInt8](repeating: 0, count: 1)
            let written = probe.withUnsafeMutableBufferPointer { destination -> Int in
                guard let dst = destination.baseAddress else { return 0 }
                return compressed.withUnsafeBufferPointer { source -> Int in
                    guard let src = source.baseAddress else { return 0 }
                    return compression_decode_buffer(
                        dst,
                        destination.count,
                        src,
                        source.count,
                        nil,
                        COMPRESSION_ZLIB
                    )
                }
            }
            guard written == 0 else {
                throw ThemePackError.invalidArchive("could not unpack \"\(path)\"")
            }
            return []
        }

        var output = [UInt8](repeating: 0, count: expectedSize)
        let written = output.withUnsafeMutableBufferPointer { destination -> Int in
            guard let dst = destination.baseAddress else { return 0 }
            return compressed.withUnsafeBufferPointer { source -> Int in
                guard let src = source.baseAddress else { return 0 }
                return compression_decode_buffer(
                    dst,
                    destination.count,
                    src,
                    source.count,
                    nil,
                    COMPRESSION_ZLIB
                )
            }
        }
        guard written == expectedSize else {
            throw ThemePackError.invalidArchive("could not unpack \"\(path)\"")
        }
        return output
    }

    private static func crc32(_ bytes: [UInt8]) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in bytes {
            let tableIndex = Int((crc ^ UInt32(byte)) & 0xFF)
            crc = crcTable[tableIndex] ^ (crc >> 8)
        }
        return crc ^ 0xFFFF_FFFF
    }

    private static func readUInt16LE(_ bytes: [UInt8], at offset: Int) -> UInt16? {
        guard offset >= 0, offset + 2 <= bytes.count else { return nil }
        return UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
    }

    private static func readUInt32LE(_ bytes: [UInt8], at offset: Int) -> UInt32? {
        guard offset >= 0, offset + 4 <= bytes.count else { return nil }
        return UInt32(bytes[offset])
            | (UInt32(bytes[offset + 1]) << 8)
            | (UInt32(bytes[offset + 2]) << 16)
            | (UInt32(bytes[offset + 3]) << 24)
    }

    private static func readUInt32BE(_ bytes: [UInt8], at offset: Int) -> UInt32? {
        guard offset >= 0, offset + 4 <= bytes.count else { return nil }
        return (UInt32(bytes[offset]) << 24)
            | (UInt32(bytes[offset + 1]) << 16)
            | (UInt32(bytes[offset + 2]) << 8)
            | UInt32(bytes[offset + 3])
    }

    // MARK: - Installation

    private static func themesDirectoryURL() throws -> URL {
        guard let base = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first else {
            throw ThemePackError.installFailed("Application Support is not available")
        }
        return base
            .appendingPathComponent("Lo-Bit", isDirectory: true)
            .appendingPathComponent("Themes", isDirectory: true)
    }

    private static func fileURL(in root: URL, relativePath: String) -> URL {
        var url = root
        for component in relativePath.split(separator: "/") {
            url = url.appendingPathComponent(String(component), isDirectory: false)
        }
        return url
    }

    private static func install(_ contents: ThemePackArchiveContents) throws {
        let fileManager = FileManager.default
        let themesDirectory = try themesDirectoryURL()
        let id = contents.manifest.id
        let destination = themesDirectory.appendingPathComponent(id, isDirectory: true)
        let staging = themesDirectory.appendingPathComponent(
            ".staging-\(id)-\(UUID().uuidString)",
            isDirectory: true
        )
        let backup = themesDirectory.appendingPathComponent(
            ".backup-\(id)-\(UUID().uuidString)",
            isDirectory: true
        )

        do {
            try fileManager.createDirectory(at: themesDirectory, withIntermediateDirectories: true)
            try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
        } catch {
            throw ThemePackError.installFailed("could not create the themes folder")
        }
        defer {
            if fileManager.fileExists(atPath: staging.path) {
                try? fileManager.removeItem(at: staging)
            }
        }

        do {
            for (path, bytes) in contents.files {
                let fileURL = Self.fileURL(in: staging, relativePath: path)
                try fileManager.createDirectory(
                    at: fileURL.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try Data(bytes).write(to: fileURL, options: .atomic)
            }
        } catch {
            throw ThemePackError.installFailed("could not write the theme pack files")
        }

        var backedUpExisting = false
        var movedStagingIntoPlace = false
        do {
            if fileManager.fileExists(atPath: destination.path) {
                if fileManager.fileExists(atPath: backup.path) {
                    try? fileManager.removeItem(at: backup)
                }
                try fileManager.moveItem(at: destination, to: backup)
                backedUpExisting = true
            }
            try fileManager.moveItem(at: staging, to: destination)
            movedStagingIntoPlace = true
            if let font = contents.manifest.font {
                let installedFontURL = Self.fileURL(in: destination, relativePath: font.file)
                do {
                    try Self.registerFont(at: installedFontURL)
                } catch {
                    throw ThemePackError.fontRegistrationFailed(font.postScriptName)
                }
            }
        } catch {
            if movedStagingIntoPlace, fileManager.fileExists(atPath: destination.path) {
                try? fileManager.removeItem(at: destination)
            }
            if backedUpExisting, fileManager.fileExists(atPath: backup.path) {
                try? fileManager.moveItem(at: backup, to: destination)
            }
            if let packError = error as? ThemePackError {
                throw packError
            }
            throw ThemePackError.installFailed("could not save the theme pack")
        }

        if backedUpExisting {
            try? fileManager.removeItem(at: backup)
        }
    }

    private static func registerFont(at url: URL) throws {
        var cfError: Unmanaged<CFError>?
        let registered = CTFontManagerRegisterFontsForURL(url as CFURL, .process, &cfError)
        if registered { return }
        if let cfError {
            // kCTFontManagerErrorAlreadyRegistered (105): the same font is already registered in
            // this process (for example when reloading installed packs); treat it as success.
            if CFErrorGetCode(cfError.takeRetainedValue()) == alreadyRegisteredFontErrorCode {
                return
            }
        }
        throw ThemePackError.fontRegistrationFailed(url.lastPathComponent)
    }
}
