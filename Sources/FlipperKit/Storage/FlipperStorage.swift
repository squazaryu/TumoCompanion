import Foundation
import Combine

struct UploadProgress: Equatable {
    var currentFile: String = ""
    var filesDone: Int = 0
    var filesTotal: Int = 0
    var bytesDone: Int = 0
    var bytesTotal: Int = 0
    var finished: Bool = false
    var channel: TransferChannel = .ble
}

/// High-level Flipper SD storage operations built on the RPC session.
/// Handles streaming reads/writes and recursive folder upload — the key
/// "upload whole folders, not one file at a time" requirement.
final class FlipperStorage {
    let rpc: FlipperRPC
    /// Max payload per WriteRequest chunk. The RPC stream is flow-controlled at
    /// the firmware's `RPC_BUFFER_SIZE`, but one Storage frame may carry more
    /// than that: the firmware drains the stream while decoding. 512-byte
    /// frames made a 7 MB community app tens of thousands of tiny RPC round
    /// trips and exposed the transfer to repeated timeouts; 4 KiB keeps each
    /// frame well inside the protobuf byte-array limit while cutting that
    /// overhead by 8×. The value is user-tunable (4–8 KiB) for hardware with a
    /// correspondingly larger RPC credit window.
    private var chunkSize: Int { TransferTuning.chunkBytes() }

    /// Fires (with the written path) after every successful write/upload, so
    /// any list view showing device contents can re-sync itself. Shared across
    /// all FlipperStorage instances since views and the updater each make their
    /// own. Delivered on the main run loop.
    static let didChange = PassthroughSubject<String, Never>()

    init(rpc: FlipperRPC = .shared) { self.rpc = rpc }

    // MARK: - Listing

    func list(_ path: String) async throws -> [FlipperFile] {
        let responses = try await rpc.command { main in
            main.content = .storageListRequest({
                var r = PBStorage_ListRequest()
                r.path = path
                return r
            }())
        }
        var files: [FlipperFile] = []
        for r in responses {
            if case .storageListResponse(let lr) = r.content {
                for f in lr.file {
                    let isDir = f.type == .dir
                    let full = path == "/" ? "/\(f.name)" : "\(path)/\(f.name)"
                    files.append(FlipperFile(name: f.name, path: full,
                                             isDirectory: isDir, size: f.size))
                }
            }
        }
        return files.sorted {
            if $0.isDirectory != $1.isDirectory { return $0.isDirectory && !$1.isDirectory }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    /// On-device md5 of a file, or nil if it doesn't exist / errors.
    func md5(_ path: String) async -> String? {
        try? await checkedMD5(path)
    }

    /// On-device MD5 that keeps transport failures observable to callers which
    /// must not confuse a disconnected Flipper with a missing file.
    func checkedMD5(_ path: String) async throws -> String? {
        try await checkedMD5(path, timeout: 20)
    }

    func checkedMD5(_ path: String, timeout: TimeInterval) async throws -> String? {
        do {
            let responses = try await rpc.command(timeout: timeout) { main in
                main.content = .storageMd5SumRequest({
                    var r = PBStorage_Md5sumRequest(); r.path = path; return r
                }())
            }
            for r in responses {
                if case .storageMd5SumResponse(let mr) = r.content {
                    guard !mr.md5Sum.isEmpty else { throw FlipperRPCError.decode }
                    return mr.md5Sum
                }
            }
            throw FlipperRPCError.decode
        } catch FlipperRPCError.status(.errorStorageNotExist) {
            return nil
        }
    }

    /// File modification time (Unix seconds), or nil on error.
    func timestamp(_ path: String) async -> UInt32? {
        do {
            let responses = try await rpc.command(timeout: 15) { main in
                main.content = .storageTimestampRequest({
                    var r = PBStorage_TimestampRequest(); r.path = path; return r
                }())
            }
            for r in responses {
                if case .storageTimestampResponse(let tr) = r.content { return tr.timestamp }
            }
        } catch { }
        return nil
    }

    /// True only when Storage Stat confirms a file or directory. Do not derive
    /// existence from Timestamp: current firmware can return a stale timestamp for
    /// a missing FAT path while Stat and MD5 correctly report NOT_EXIST.
    func exists(_ path: String) async -> Bool {
        do {
            let responses = try await rpc.command(timeout: 15) { main in
                main.content = .storageStatRequest({
                    var r = PBStorage_StatRequest(); r.path = path; return r
                }())
            }
            for response in responses {
                if case .storageStatResponse(let stat) = response.content {
                    return stat.hasFile
                }
            }
        } catch { }
        return false
    }

    func makeDirectory(_ path: String) async throws {
        try await DeviceFileMutationGate.withMutation { try await self.makeDirectoryUnlocked(path) }
    }
    private func makeDirectoryUnlocked(_ path: String) async throws {
        do {
            _ = try await rpc.command { main in
                main.content = .storageMkdirRequest({
                    var r = PBStorage_MkdirRequest(); r.path = path; return r
                }())
            }
        } catch FlipperRPCError.status(let s) where s == .errorStorageExist {
            // Directory already exists — fine for recursive upload.
        }
    }

    func delete(_ path: String, recursive: Bool = false) async throws {
        try await DeviceFileMutationGate.withMutation { try await self.deleteUnlocked(path,recursive:recursive) }
    }
    private func deleteUnlocked(_ path: String, recursive: Bool) async throws {
        // Recursive deletes (staging / rollback trees) can touch many files; give the
        // device generous time so a busy SD doesn't trip the default 30 s ceiling.
        _ = try await rpc.command(timeout: 90) { main in
            main.content = .storageDeleteRequest({
                var r = PBStorage_DeleteRequest(); r.path = path; r.recursive = recursive; return r
            }())
        }
        let p = path
        DispatchQueue.main.async { Self.didChange.send(p) }
    }

    /// Move / rename a file or folder (Flipper `storage rename` = move when the
    /// destination is in another directory). Same-SD only; destination dir must exist.
    func move(_ from: String, to newPath: String) async throws {
        try await DeviceFileMutationGate.withMutation { try await self.moveUnlocked(from,to:newPath) }
    }
    private func moveUnlocked(_ from: String, to newPath: String) async throws {
        // Flipper `rename` is copy + remove on the SD, so a large file (≈300 KB) over a
        // loaded BLE link can exceed the default 30 s ceiling. Give it room — this was a
        // cause of "command timed out" mid-install.
        _ = try await rpc.command(timeout: 90) { main in
            main.content = .storageRenameRequest({
                var r = PBStorage_RenameRequest(); r.oldPath = from; r.newPath = newPath; return r
            }())
        }
        let np = newPath
        DispatchQueue.main.async { Self.didChange.send(np) }
    }

    // MARK: - Read

    /// A single range is bounded; callers can request consecutive ranges for
    /// larger files. Partial replies and old firmware full-file replies are
    /// rejected by RPC before data can be returned as the requested slice.
    static let maximumRangeReadBytes: UInt32 = 1_048_576

    func readRange(_ path: String, offset: UInt32, count: UInt32) async throws -> Data {
        guard count <= Self.maximumRangeReadBytes else { throw FlipperRPCError.responseTooLarge }
        guard count > 0 else { return Data() }
        let responses = try await rpc.command(
            timeout: 120, maxStorageReadBytes: Int(count), requireRangedRead: true
        ) { main in
            var request = PBStorage_ReadRequest()
            request.path = path
            request.offset = offset
            request.size = count
            main.content = .storageReadRequest(request)
        }
        var data = Data()
        for response in responses {
            if case .storageReadResponse(let chunk) = response.content {
                data.append(chunk.file.data)
            }
        }
        return data
    }

    func read(_ path: String) async throws -> Data {
        try await read(path, maximumBytes: Int.max)
    }

    func read(_ path: String, maximumBytes: Int) async throws -> Data {
        let responses = try await rpc.command(timeout: 120, maxStorageReadBytes: maximumBytes) { main in
            main.content = .storageReadRequest({
                var r = PBStorage_ReadRequest(); r.path = path; return r
            }())
        }
        var data = Data()
        for r in responses {
            if case .storageReadResponse(let rr) = r.content {
                data.append(rr.file.data)
            }
        }
        return data
    }

    // MARK: - Write

    /// Write `data` to `path` in chunks. `progress` is called with the running
    /// number of bytes pushed to the Flipper (for a live progress bar).
    func write(_ path: String, data: Data,
               progress: (@Sendable (Int) -> Void)? = nil) async throws {
        try await write(
            path,
            data: data,
            progress: progress,
            isStopRequested: { false }
        )
    }

    /// Cancellable streaming write used only for transaction staging. When Stop is
    /// requested, RPC finishes the current acknowledged block as the final block so
    /// the Flipper closes the partial staging file cleanly before cancellation is
    /// surfaced to the installer.
    func write(
        _ path: String,
        data: Data,
        progress: (@Sendable (Int) -> Void)?,
        isStopRequested: @escaping @Sendable () -> Bool
    ) async throws {
        try await DeviceFileMutationGate.withMutation {
            try await self.writeUnlocked(path,data:data,progress:progress,isStopRequested:isStopRequested)
        }
    }
    private func writeUnlocked(
        _ path: String, data: Data, progress: (@Sendable (Int) -> Void)?,
        isStopRequested: @escaping @Sendable () -> Bool
    ) async throws {
        if isStopRequested() { throw CancellationError() }
        var configures: [(inout PB_Main) -> Void] = []
        var offset = 0
        repeat {
            let end = min(offset + chunkSize, data.count)
            let chunk = data.subdata(in: offset..<end)
            configures.append { main in
                main.content = .storageWriteRequest({
                    var r = PBStorage_WriteRequest()
                    r.path = path
                    var file = PBStorage_File()
                    file.data = chunk
                    r.file = file
                    return r
                }())
            }
            offset = end
        } while offset < data.count

        if configures.isEmpty {           // empty file
            configures.append { main in
                main.content = .storageWriteRequest({
                    var r = PBStorage_WriteRequest(); r.path = path
                    r.file = PBStorage_File(); return r
                }())
            }
        }
        let total = data.count
        let chunk = chunkSize
        // 60s is a STALL threshold (resets on every chunk ack), not a ceiling on total
        // duration — see commandStreaming's doc comment. A large file (several MB, e.g.
        // an ESP32 flasher .fap) can take minutes end to end without ever going 60s
        // without progress; a genuinely dead link is still caught within ~60s of going
        // quiet, same as before this used to be a single fixed 300s ceiling on the whole
        // transfer (which large files could exceed even while healthy).
        // 4 KiB frames keep the staging path from turning a large FAP into tens of
        // thousands of 512-byte RPC round trips. Keep a generous final-response
        // stall allowance: the Flipper can still be flushing the last block to SD
        // after the app has queued every byte, which is exactly the 100%-then-retry
        // pattern seen on large Community apps.
        _ = try await rpc.commandStreaming(
            timeout: 120,
            onFrameSent: { sent in progress?(min(sent * chunk, total)) },
            shouldStop: isStopRequested,
            configures
        )
        progress?(total)
        let p = path
        DispatchQueue.main.async { Self.didChange.send(p) }
    }

    // MARK: - Recursive folder upload

    /// Upload an entire local directory tree to `destination` on the Flipper,
    /// creating subdirectories as needed and reporting progress.
    func uploadFolder(localURL: URL, to destination: String,
                      progress: @escaping (UploadProgress) -> Void) async throws {
        try await DeviceFileMutationGate.withMutation {
            try await self.uploadFolderUnlocked(localURL:localURL,to:destination,progress:progress)
        }
    }

    private func uploadFolderUnlocked(localURL: URL, to destination: String,
                                     progress: @escaping (UploadProgress) -> Void) async throws {
        let fm = FileManager.default
        var fileURLs: [URL] = []
        var totalBytes = 0
        if let en = fm.enumerator(at: localURL, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey]) {
            for case let url as URL in en {
                let vals = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
                if vals.isRegularFile == true {
                    fileURLs.append(url)
                    totalBytes += vals.fileSize ?? 0
                }
            }
        }

        var state = UploadProgress(filesTotal: fileURLs.count, bytesTotal: totalBytes, channel: channel)
        progress(state)

        try await makeDirectory(destination)
        let rootName = localURL.lastPathComponent
        let base = destination.hasSuffix("/") ? String(destination.dropLast()) : destination
        let rootRemote = "\(base)/\(rootName)"
        try await makeDirectory(rootRemote)

        for url in fileURLs {
            let rel = url.path.replacingOccurrences(of: localURL.path, with: "")
                .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            let remotePath = "\(rootRemote)/\(rel)"

            // Ensure intermediate directories exist.
            let comps = remotePath.split(separator: "/").dropLast()
            var acc = ""
            for c in comps {
                acc += "/\(c)"
                if acc != rootRemote && acc.hasPrefix(rootRemote) {
                    try await makeDirectory(acc)
                }
            }

            state.currentFile = rel
            progress(state)
            let data = try Data(contentsOf: url)
            try await write(remotePath, data: data)
            state.filesDone += 1
            state.bytesDone += data.count
            progress(state)
        }
        state.finished = true
        progress(state)
    }
}
