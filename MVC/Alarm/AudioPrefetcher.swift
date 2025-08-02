import Foundation

/// AudioPrefetcher orchestrates the content generation and TTS process for alarm prefetch
class AudioPrefetcher {
    static let shared = AudioPrefetcher()
    
    private let apiClient = APIClient.shared
    private let storageManager = StorageManager.shared
    private var currentOperation: PrefetchOperation?
    
    private init() {}
    
    // MARK: - Public Methods
    
    /// Prefetch audio content for an alarm
    func prefetchAudio(for alarm: Alarm, completion: @escaping (Result<String, PrefetchError>) -> Void) {
        guard alarm.isAIEnabled else {
            completion(.failure(.aiNotEnabled))
            return
        }
        
        guard currentOperation == nil else {
            completion(.failure(.operationInProgress))
            return
        }
        
        let operation = PrefetchOperation(alarm: alarm, completion: completion)
        currentOperation = operation
        
        print("Starting prefetch for alarm \(alarm.uuid.uuidString)")
        
        // Step 1: Generate content using Grok
        generateContent(operation: operation)
    }
    
    /// Cancel the current prefetch operation
    func cancelCurrentOperation() {
        currentOperation?.cancel()
        currentOperation = nil
    }
    
    // MARK: - Private Methods
    
    private func generateContent(operation: PrefetchOperation) {
        guard !operation.isCancelled else {
            completeOperation(operation, with: .failure(.operationCancelled))
            return
        }
        
        print("Generating content for alarm \(operation.alarm.uuid.uuidString)")
        
        apiClient.generateContent(for: operation.alarm) { [weak self] result in
            guard let self = self, !operation.isCancelled else {
                self?.completeOperation(operation, with: .failure(.operationCancelled))
                return
            }
            
            switch result {
            case .success(let content):
                print("Content generated successfully")
                operation.generatedContent = content
                
                // Update the alarm with the generated content
                operation.alarm.lastGeneratedContent = content
                
                // Step 2: Convert to speech
                self.convertToSpeech(operation: operation, content: content)
                
            case .failure(let error):
                print("Content generation failed: \(error)")
                self.completeOperation(operation, with: .failure(.contentGenerationFailed(error)))
            }
        }
    }
    
    private func convertToSpeech(operation: PrefetchOperation, content: String) {
        guard !operation.isCancelled else {
            completeOperation(operation, with: .failure(.operationCancelled))
            return
        }
        
        print("Converting content to speech for alarm \(operation.alarm.uuid.uuidString)")
        
        // Limit content to ~30 seconds worth of speech (approximately 250 characters)
        let truncatedContent = truncateContentForSpeech(content)
        
        apiClient.convertTextToSpeech(
            text: truncatedContent,
            voiceId: operation.alarm.voiceID
        ) { [weak self] result in
            guard let self = self, !operation.isCancelled else {
                self?.completeOperation(operation, with: .failure(.operationCancelled))
                return
            }
            
            switch result {
            case .success(let audioData):
                print("Text-to-speech conversion successful")
                
                // Step 3: Save audio file
                self.saveAudioFile(operation: operation, audioData: audioData)
                
            case .failure(let error):
                print("Text-to-speech conversion failed: \(error)")
                self.completeOperation(operation, with: .failure(.speechConversionFailed(error)))
            }
        }
    }
    
    private func saveAudioFile(operation: PrefetchOperation, audioData: Data) {
        guard !operation.isCancelled else {
            completeOperation(operation, with: .failure(.operationCancelled))
            return
        }
        
        print("Saving audio file for alarm \(operation.alarm.uuid.uuidString)")
        
        storageManager.saveAudioFile(data: audioData, for: operation.alarm) { [weak self] result in
            guard let self = self, !operation.isCancelled else {
                self?.completeOperation(operation, with: .failure(.operationCancelled))
                return
            }
            
            switch result {
            case .success(let filePath):
                print("Audio file saved successfully: \(filePath)")
                
                // Update alarm data
                Store.shared.alarms.update(operation.alarm)
                
                self.completeOperation(operation, with: .success(filePath))
                
            case .failure(let error):
                print("Audio file save failed: \(error)")
                self.completeOperation(operation, with: .failure(.audioSaveFailed(error)))
            }
        }
    }
    
    private func completeOperation(_ operation: PrefetchOperation, with result: Result<String, PrefetchError>) {
        DispatchQueue.main.async {
            operation.completion(result)
            
            if self.currentOperation === operation {
                self.currentOperation = nil
            }
        }
    }
    
    private func truncateContentForSpeech(_ content: String, maxLength: Int = 250) -> String {
        guard content.count > maxLength else { return content }
        
        let truncated = String(content.prefix(maxLength))
        
        // Try to cut at the last complete sentence
        if let lastPeriod = truncated.lastIndex(of: ".") {
            return String(truncated[...lastPeriod])
        }
        
        // If no period found, cut at the last space
        if let lastSpace = truncated.lastIndex(of: " ") {
            return String(truncated[...lastSpace]) + "..."
        }
        
        return truncated + "..."
    }
}

// MARK: - Supporting Types

private class PrefetchOperation {
    let alarm: Alarm
    let completion: (Result<String, PrefetchError>) -> Void
    var generatedContent: String?
    private(set) var isCancelled = false
    
    init(alarm: Alarm, completion: @escaping (Result<String, PrefetchError>) -> Void) {
        self.alarm = alarm
        self.completion = completion
    }
    
    func cancel() {
        isCancelled = true
    }
}

enum PrefetchError: LocalizedError {
    case aiNotEnabled
    case operationInProgress
    case operationCancelled
    case contentGenerationFailed(APIError)
    case speechConversionFailed(APIError)
    case audioSaveFailed(StorageError)
    
    var errorDescription: String? {
        switch self {
        case .aiNotEnabled:
            return "AI content generation is not enabled for this alarm"
        case .operationInProgress:
            return "A prefetch operation is already in progress"
        case .operationCancelled:
            return "Prefetch operation was cancelled"
        case .contentGenerationFailed(let error):
            return "Content generation failed: \(error.localizedDescription)"
        case .speechConversionFailed(let error):
            return "Speech conversion failed: \(error.localizedDescription)"
        case .audioSaveFailed(let error):
            return "Audio save failed: \(error.localizedDescription)"
        }
    }
}