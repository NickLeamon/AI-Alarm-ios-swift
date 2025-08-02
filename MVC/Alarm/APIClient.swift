import Foundation

// MARK: - API Response Models
struct GrokResponse: Codable {
    let choices: [GrokChoice]
    let usage: GrokUsage?
}

struct GrokChoice: Codable {
    let message: GrokMessage
    let finishReason: String?
    
    enum CodingKeys: String, CodingKey {
        case message
        case finishReason = "finish_reason"
    }
}

struct GrokMessage: Codable {
    let role: String
    let content: String
}

struct GrokUsage: Codable {
    let promptTokens: Int?
    let completionTokens: Int?
    let totalTokens: Int?
    
    enum CodingKeys: String, CodingKey {
        case promptTokens = "prompt_tokens"
        case completionTokens = "completion_tokens"
        case totalTokens = "total_tokens"
    }
}

struct SpeechifyTTSRequest: Codable {
    let voiceId: String
    let input: String
    let options: SpeechifyTTSOptions
    
    enum CodingKeys: String, CodingKey {
        case voiceId = "voice_id"
        case input
        case options
    }
}

struct SpeechifyTTSOptions: Codable {
    let speed: Double
    let format: String
    
    init(speed: Double = 1.0, format: String = "mp3") {
        self.speed = speed
        self.format = format
    }
}

struct SpeechifyVoice: Codable {
    let id: String
    let name: String
    let language: String
    let gender: String
    let isLocked: Bool
    
    enum CodingKeys: String, CodingKey {
        case id
        case name
        case language
        case gender
        case isLocked = "is_locked"
    }
}

struct SpeechifyVoicesResponse: Codable {
    let voices: [SpeechifyVoice]
}

// MARK: - API Client
class APIClient {
    static let shared = APIClient()
    
    private let session: URLSession
    private let config = ConfigManager.shared
    
    private init() {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 60
        self.session = URLSession(configuration: configuration)
    }
    
    // MARK: - Grok API Methods
    
    /// Generate content using Grok API
    func generateContent(for alarm: Alarm, completion: @escaping (Result<String, APIError>) -> Void) {
        guard !config.grokAPIKey.isEmpty else {
            completion(.failure(.missingAPIKey("GROK_API_KEY")))
            return
        }
        
        let prompt = buildPrompt(for: alarm)
        let requestBody = GrokRequest(prompt: prompt)
        
        guard let url = URL(string: "\(config.grokBaseURL)/v1/chat/completions") else {
            completion(.failure(.invalidURL))
            return
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(config.grokAPIKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        do {
            request.httpBody = try JSONEncoder().encode(requestBody)
        } catch {
            completion(.failure(.encodingError(error)))
            return
        }
        
        session.dataTask(with: request) { data, response, error in
            if let error = error {
                completion(.failure(.networkError(error)))
                return
            }
            
            guard let httpResponse = response as? HTTPURLResponse else {
                completion(.failure(.invalidResponse))
                return
            }
            
            guard 200...299 ~= httpResponse.statusCode else {
                completion(.failure(.httpError(httpResponse.statusCode)))
                return
            }
            
            guard let data = data else {
                completion(.failure(.noData))
                return
            }
            
            do {
                let grokResponse = try JSONDecoder().decode(GrokResponse.self, from: data)
                let content = grokResponse.choices.first?.message.content ?? ""
                completion(.success(content))
            } catch {
                completion(.failure(.decodingError(error)))
            }
        }.resume()
    }
    
    // MARK: - Speechify API Methods
    
    /// Fetch available voices
    func fetchVoices(completion: @escaping (Result<[SpeechifyVoice], APIError>) -> Void) {
        guard !config.speechifyToken.isEmpty else {
            completion(.failure(.missingAPIKey("SPEECHIFY_TOKEN")))
            return
        }
        
        guard let url = URL(string: "\(config.speechifyBaseURL)/v1/voices") else {
            completion(.failure(.invalidURL))
            return
        }
        
        var request = URLRequest(url: url)
        request.setValue("Bearer \(config.speechifyToken)", forHTTPHeaderField: "Authorization")
        
        session.dataTask(with: request) { data, response, error in
            if let error = error {
                completion(.failure(.networkError(error)))
                return
            }
            
            guard let data = data else {
                completion(.failure(.noData))
                return
            }
            
            do {
                let voicesResponse = try JSONDecoder().decode(SpeechifyVoicesResponse.self, from: data)
                completion(.success(voicesResponse.voices))
            } catch {
                completion(.failure(.decodingError(error)))
            }
        }.resume()
    }
    
    /// Convert text to speech using Speechify
    func convertTextToSpeech(text: String, voiceId: String, completion: @escaping (Result<Data, APIError>) -> Void) {
        guard !config.speechifyToken.isEmpty else {
            completion(.failure(.missingAPIKey("SPEECHIFY_TOKEN")))
            return
        }
        
        guard let url = URL(string: "\(config.speechifyBaseURL)/v1/audio/speech") else {
            completion(.failure(.invalidURL))
            return
        }
        
        let requestBody = SpeechifyTTSRequest(
            voiceId: voiceId,
            input: text,
            options: SpeechifyTTSOptions()
        )
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(config.speechifyToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        do {
            request.httpBody = try JSONEncoder().encode(requestBody)
        } catch {
            completion(.failure(.encodingError(error)))
            return
        }
        
        session.dataTask(with: request) { data, response, error in
            if let error = error {
                completion(.failure(.networkError(error)))
                return
            }
            
            guard let httpResponse = response as? HTTPURLResponse else {
                completion(.failure(.invalidResponse))
                return
            }
            
            guard 200...299 ~= httpResponse.statusCode else {
                completion(.failure(.httpError(httpResponse.statusCode)))
                return
            }
            
            guard let data = data else {
                completion(.failure(.noData))
                return
            }
            
            completion(.success(data))
        }.resume()
    }
    
    // MARK: - Private Helper Methods
    
    private func buildPrompt(for alarm: Alarm) -> String {
        let currentDate = DateFormatter.localizedString(from: Date(), dateStyle: .full, timeStyle: .none)
        let alarmTime = alarm.formattedTime
        
        switch alarm.contentType {
        case .greeting:
            return "Generate a friendly, personalized wake-up greeting for someone waking up at \(alarmTime) on \(currentDate). Keep it under 30 seconds when spoken. Custom context: \(alarm.customPrompt)"
            
        case .weather:
            return "Generate a brief weather update for today, \(currentDate). Include temperature, conditions, and any notable weather alerts. Keep it under 30 seconds when spoken. Custom context: \(alarm.customPrompt)"
            
        case .news:
            return "Generate a brief news summary for \(currentDate). Include 2-3 top headlines relevant to general interest. Keep it under 30 seconds when spoken. Custom context: \(alarm.customPrompt)"
            
        case .motivational:
            return "Generate an inspiring, motivational message to start the day on \(currentDate). Include an uplifting quote or positive affirmation. Keep it under 30 seconds when spoken. Custom context: \(alarm.customPrompt)"
            
        case .custom:
            return alarm.customPrompt
        }
    }
}

// MARK: - Request Models
struct GrokRequest: Codable {
    let model: String
    let messages: [GrokMessage]
    let maxTokens: Int
    let temperature: Double
    
    init(prompt: String, model: String = "grok-beta", maxTokens: Int = 150, temperature: Double = 0.7) {
        self.model = model
        self.messages = [
            GrokMessage(role: "system", content: "You are a helpful assistant that generates brief, engaging content for alarm wake-up messages."),
            GrokMessage(role: "user", content: prompt)
        ]
        self.maxTokens = maxTokens
        self.temperature = temperature
    }
    
    enum CodingKeys: String, CodingKey {
        case model
        case messages
        case maxTokens = "max_tokens"
        case temperature
    }
}

// MARK: - Error Types
enum APIError: LocalizedError {
    case missingAPIKey(String)
    case invalidURL
    case networkError(Error)
    case httpError(Int)
    case noData
    case encodingError(Error)
    case decodingError(Error)
    case invalidResponse
    
    var errorDescription: String? {
        switch self {
        case .missingAPIKey(let key):
            return "Missing API key: \(key)"
        case .invalidURL:
            return "Invalid URL"
        case .networkError(let error):
            return "Network error: \(error.localizedDescription)"
        case .httpError(let statusCode):
            return "HTTP error: \(statusCode)"
        case .noData:
            return "No data received"
        case .encodingError(let error):
            return "Encoding error: \(error.localizedDescription)"
        case .decodingError(let error):
            return "Decoding error: \(error.localizedDescription)"
        case .invalidResponse:
            return "Invalid response"
        }
    }
}