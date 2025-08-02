import Foundation

/// StorageManager handles audio file I/O operations and Library/Sounds directory management
class StorageManager {
    static let shared = StorageManager()
    
    private let fileManager = FileManager.default
    private let config = ConfigManager.shared
    
    private init() {
        setupSoundsDirectory()
    }
    
    // MARK: - Directory Management
    
    /// Get the Library/Sounds directory URL
    var soundsDirectoryURL: URL {
        let libraryURL = fileManager.urls(for: .libraryDirectory, in: .userDomainMask).first!
        return libraryURL.appendingPathComponent("Sounds")
    }
    
    /// Ensure the Library/Sounds directory exists
    private func setupSoundsDirectory() {
        let soundsURL = soundsDirectoryURL
        
        if !fileManager.fileExists(atPath: soundsURL.path) {
            do {
                try fileManager.createDirectory(at: soundsURL, withIntermediateDirectories: true, attributes: nil)
                print("Created Sounds directory at: \(soundsURL.path)")
            } catch {
                print("Failed to create Sounds directory: \(error)")
            }
        }
    }
    
    // MARK: - Audio File Operations
    
    /// Save audio data to a file for the given alarm
    func saveAudioFile(data: Data, for alarm: Alarm, completion: @escaping (Result<String, StorageError>) -> Void) {
        let fileName = "\(alarm.uuid.uuidString).mp3"
        let fileURL = soundsDirectoryURL.appendingPathComponent(fileName)
        
        DispatchQueue.global(qos: .utility).async {
            do {
                try data.write(to: fileURL)
                
                // Update the alarm's audio path
                alarm.lastGeneratedAudioPath = fileURL.path
                
                DispatchQueue.main.async {
                    completion(.success(fileURL.path))
                }
            } catch {
                DispatchQueue.main.async {
                    completion(.failure(.writeError(error)))
                }
            }
        }
    }
    
    /// Check if audio file exists for the given alarm
    func audioFileExists(for alarm: Alarm) -> Bool {
        let fileName = "\(alarm.uuid.uuidString).mp3"
        let fileURL = soundsDirectoryURL.appendingPathComponent(fileName)
        return fileManager.fileExists(atPath: fileURL.path)
    }
    
    /// Get the audio file URL for the given alarm
    func audioFileURL(for alarm: Alarm) -> URL {
        let fileName = "\(alarm.uuid.uuidString).mp3"
        return soundsDirectoryURL.appendingPathComponent(fileName)
    }
    
    /// Delete audio file for the given alarm
    func deleteAudioFile(for alarm: Alarm, completion: @escaping (Result<Void, StorageError>) -> Void) {
        let fileURL = audioFileURL(for: alarm)
        
        DispatchQueue.global(qos: .utility).async {
            do {
                if self.fileManager.fileExists(atPath: fileURL.path) {
                    try self.fileManager.removeItem(at: fileURL)
                }
                
                DispatchQueue.main.async {
                    completion(.success(()))
                }
            } catch {
                DispatchQueue.main.async {
                    completion(.failure(.deleteError(error)))
                }
            }
        }
    }
    
    // MARK: - Cleanup Operations
    
    /// Get all audio files in the Sounds directory with their creation dates
    func getAllAudioFiles() -> [AudioFileInfo] {
        do {
            let fileURLs = try fileManager.contentsOfDirectory(
                at: soundsDirectoryURL,
                includingPropertiesForKeys: [.creationDateKey, .fileSizeKey],
                options: [.skipsHiddenFiles]
            )
            
            return fileURLs.compactMap { url in
                guard url.pathExtension.lowercased() == "mp3" else { return nil }
                
                do {
                    let attributes = try fileManager.attributesOfItem(atPath: url.path)
                    let creationDate = attributes[.creationDate] as? Date ?? Date.distantPast
                    let fileSize = attributes[.size] as? Int64 ?? 0
                    
                    return AudioFileInfo(
                        url: url,
                        creationDate: creationDate,
                        fileSize: fileSize
                    )
                } catch {
                    print("Failed to get attributes for file \(url.path): \(error)")
                    return nil
                }
            }
        } catch {
            print("Failed to list audio files: \(error)")
            return []
        }
    }
    
    /// Clean up old audio files based on retention policy
    func cleanupOldAudioFiles(completion: @escaping (Result<CleanupResult, StorageError>) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            let allFiles = self.getAllAudioFiles()
            let retentionDate = Date().addingTimeInterval(-TimeInterval(self.config.audioFileRetentionDays * 24 * 60 * 60))
            
            let filesToDelete = allFiles.filter { $0.creationDate < retentionDate }
            
            var deletedCount = 0
            var deletedSize: Int64 = 0
            var errors: [Error] = []
            
            for fileInfo in filesToDelete {
                do {
                    try self.fileManager.removeItem(at: fileInfo.url)
                    deletedCount += 1
                    deletedSize += fileInfo.fileSize
                } catch {
                    errors.append(error)
                }
            }
            
            let result = CleanupResult(
                deletedFiles: deletedCount,
                freedBytes: deletedSize,
                errors: errors
            )
            
            DispatchQueue.main.async {
                if errors.isEmpty {
                    completion(.success(result))
                } else {
                    completion(.failure(.cleanupError(errors.first!)))
                }
            }
        }
    }
    
    /// Get storage usage statistics
    func getStorageUsage(completion: @escaping (Result<StorageUsage, StorageError>) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            let allFiles = self.getAllAudioFiles()
            
            let totalFiles = allFiles.count
            let totalSize = allFiles.reduce(0) { $0 + $1.fileSize }
            let oldestFile = allFiles.min(by: { $0.creationDate < $1.creationDate })
            let newestFile = allFiles.max(by: { $0.creationDate < $1.creationDate })
            
            let usage = StorageUsage(
                totalFiles: totalFiles,
                totalBytes: totalSize,
                oldestFileDate: oldestFile?.creationDate,
                newestFileDate: newestFile?.creationDate
            )
            
            DispatchQueue.main.async {
                completion(.success(usage))
            }
        }
    }
}

// MARK: - Supporting Types

struct AudioFileInfo {
    let url: URL
    let creationDate: Date
    let fileSize: Int64
}

struct CleanupResult {
    let deletedFiles: Int
    let freedBytes: Int64
    let errors: [Error]
    
    var formattedSize: String {
        return ByteCountFormatter.string(fromByteCount: freedBytes, countStyle: .file)
    }
}

struct StorageUsage {
    let totalFiles: Int
    let totalBytes: Int64
    let oldestFileDate: Date?
    let newestFileDate: Date?
    
    var formattedSize: String {
        return ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file)
    }
}

enum StorageError: LocalizedError {
    case writeError(Error)
    case deleteError(Error)
    case cleanupError(Error)
    case directoryCreationError(Error)
    
    var errorDescription: String? {
        switch self {
        case .writeError(let error):
            return "Failed to write audio file: \(error.localizedDescription)"
        case .deleteError(let error):
            return "Failed to delete audio file: \(error.localizedDescription)"
        case .cleanupError(let error):
            return "Failed to cleanup audio files: \(error.localizedDescription)"
        case .directoryCreationError(let error):
            return "Failed to create directory: \(error.localizedDescription)"
        }
    }
}