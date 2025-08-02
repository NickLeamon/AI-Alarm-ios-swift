import Foundation

/// CleanupService manages periodic cleanup of old audio files and maintenance tasks
class CleanupService {
    static let shared = CleanupService()
    
    private let storageManager = StorageManager.shared
    private let config = ConfigManager.shared
    private var cleanupTimer: Timer?
    
    private init() {}
    
    // MARK: - Periodic Cleanup
    
    /// Start periodic cleanup timer (runs every 24 hours)
    func startPeriodicCleanup() {
        stopPeriodicCleanup()
        
        // Run cleanup every 24 hours
        cleanupTimer = Timer.scheduledTimer(withTimeInterval: 24 * 60 * 60, repeats: true) { _ in
            self.performCleanup()
        }
        
        // Perform initial cleanup after a short delay
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) {
            self.performCleanup()
        }
        
        print("Started periodic cleanup service")
    }
    
    /// Stop periodic cleanup timer
    func stopPeriodicCleanup() {
        cleanupTimer?.invalidate()
        cleanupTimer = nil
        print("Stopped periodic cleanup service")
    }
    
    // MARK: - Cleanup Operations
    
    /// Perform cleanup based on retention policy
    func performCleanup(completion: ((Result<CleanupResult, StorageError>) -> Void)? = nil) {
        print("Starting cleanup operation")
        
        storageManager.cleanupOldAudioFiles { result in
            switch result {
            case .success(let cleanupResult):
                print("Cleanup completed: deleted \(cleanupResult.deletedFiles) files, freed \(cleanupResult.formattedSize)")
                
                // Log cleanup statistics
                self.logCleanupStats(cleanupResult)
                
                // Schedule next background cleanup
                _ = BackgroundTaskScheduler.shared.scheduleCleanupTask()
                
            case .failure(let error):
                print("Cleanup failed: \(error)")
            }
            
            completion?(result)
        }
    }
    
    /// Clean up orphaned audio files (files without corresponding alarms)
    func cleanupOrphanedFiles(completion: @escaping (Result<CleanupResult, StorageError>) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            let audioFiles = self.storageManager.getAllAudioFiles()
            let alarms = Store.shared.alarms
            
            // Get all valid alarm UUIDs
            let validUUIDs = Set((0..<alarms.count).compactMap { index in
                alarms.getAlarm(at: index)?.uuid.uuidString
            })
            
            // Find orphaned files
            let orphanedFiles = audioFiles.filter { fileInfo in
                let fileName = fileInfo.url.lastPathComponent
                let fileUUID = String(fileName.dropLast(4)) // Remove .mp3 extension
                return !validUUIDs.contains(fileUUID)
            }
            
            var deletedCount = 0
            var deletedSize: Int64 = 0
            var errors: [Error] = []
            
            // Delete orphaned files
            for fileInfo in orphanedFiles {
                do {
                    try FileManager.default.removeItem(at: fileInfo.url)
                    deletedCount += 1
                    deletedSize += fileInfo.fileSize
                    print("Deleted orphaned file: \(fileInfo.url.lastPathComponent)")
                } catch {
                    errors.append(error)
                    print("Failed to delete orphaned file \(fileInfo.url.lastPathComponent): \(error)")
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
    
    /// Force cleanup all audio files (useful for debugging)
    func forceCleanupAllFiles(completion: @escaping (Result<CleanupResult, StorageError>) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            let audioFiles = self.storageManager.getAllAudioFiles()
            
            var deletedCount = 0
            var deletedSize: Int64 = 0
            var errors: [Error] = []
            
            for fileInfo in audioFiles {
                do {
                    try FileManager.default.removeItem(at: fileInfo.url)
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
    
    // MARK: - Statistics and Monitoring
    
    /// Get detailed storage usage information
    func getStorageInfo(completion: @escaping (StorageInfo) -> Void) {
        storageManager.getStorageUsage { result in
            let usage = try? result.get()
            
            self.storageManager.cleanupOldAudioFiles { cleanupResult in
                let cleanupStats = try? cleanupResult.get()
                
                let info = StorageInfo(
                    currentUsage: usage ?? StorageUsage(totalFiles: 0, totalBytes: 0, oldestFileDate: nil, newestFileDate: nil),
                    potentialCleanup: cleanupStats ?? CleanupResult(deletedFiles: 0, freedBytes: 0, errors: []),
                    retentionDays: self.config.audioFileRetentionDays
                )
                
                completion(info)
            }
        }
    }
    
    private func logCleanupStats(_ result: CleanupResult) {
        let timestamp = DateFormatter.localizedString(from: Date(), dateStyle: .short, timeStyle: .short)
        print("[\(timestamp)] Cleanup Stats: \(result.deletedFiles) files, \(result.formattedSize)")
        
        // Store cleanup stats in UserDefaults for monitoring
        var cleanupHistory = UserDefaults.standard.array(forKey: "CleanupHistory") as? [[String: Any]] ?? []
        
        let cleanupEntry: [String: Any] = [
            "timestamp": Date(),
            "deletedFiles": result.deletedFiles,
            "freedBytes": result.freedBytes,
            "hasErrors": !result.errors.isEmpty
        ]
        
        cleanupHistory.append(cleanupEntry)
        
        // Keep only last 30 cleanup entries
        if cleanupHistory.count > 30 {
            cleanupHistory = Array(cleanupHistory.suffix(30))
        }
        
        UserDefaults.standard.set(cleanupHistory, forKey: "CleanupHistory")
    }
}

// MARK: - Supporting Types
struct StorageInfo {
    let currentUsage: StorageUsage
    let potentialCleanup: CleanupResult
    let retentionDays: Int
    
    var needsCleanup: Bool {
        return potentialCleanup.deletedFiles > 0
    }
    
    var summary: String {
        return "Storage: \(currentUsage.formattedSize) (\(currentUsage.totalFiles) files), " +
               "Can free: \(potentialCleanup.formattedSize) (\(potentialCleanup.deletedFiles) files)"
    }
}