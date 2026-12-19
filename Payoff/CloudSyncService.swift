import Foundation

actor CloudSyncService {
    struct RemoteStoreRow: Codable {
        let store_code: String
        let payload: DataFile
        let updated_at: String?
    }
    
    private let encoder: JSONEncoder = {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        return enc
    }()
    
    private let decoder: JSONDecoder = {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return dec
    }()
    
    func pull(config: CloudSyncConfig) async throws -> DataFile? {
        guard let url = buildGetURL(config: config) else {
            throw URLError(.badURL)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 12
        applyAuthHeaders(to: &request, config: config)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw NSError(domain: "CloudSync", code: code, userInfo: [NSLocalizedDescriptionKey: "Pull failed (HTTP \(code))"])
        }
        
        if let rows = try? decoder.decode([RemoteStoreRow].self, from: data) {
            return rows.first?.payload
        }
        if let row = try? decoder.decode(RemoteStoreRow.self, from: data) {
            return row.payload
        }
        if let direct = try? decoder.decode(DataFile.self, from: data) {
            return direct
        }
        return nil
    }
    
    func push(payload: DataFile, config: CloudSyncConfig) async throws {
        guard let url = URL(string: config.endpointURL.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw URLError(.badURL)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 12
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("resolution=merge-duplicates,return=minimal", forHTTPHeaderField: "Prefer")
        applyAuthHeaders(to: &request, config: config)
        
        let row = RemoteStoreRow(
            store_code: config.storeCode,
            payload: payload,
            updated_at: ISO8601DateFormatter().string(from: Date())
        )
        request.httpBody = try encoder.encode(row)
        
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw NSError(domain: "CloudSync", code: code, userInfo: [NSLocalizedDescriptionKey: "Push failed (HTTP \(code))"])
        }
    }
    
    private func buildGetURL(config: CloudSyncConfig) -> URL? {
        let base = config.endpointURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var comps = URLComponents(string: base) else { return nil }
        var items = comps.queryItems ?? []
        items.append(URLQueryItem(name: "store_code", value: "eq.\(config.storeCode)"))
        items.append(URLQueryItem(name: "select", value: "store_code,payload,updated_at"))
        comps.queryItems = items
        return comps.url
    }
    
    private func applyAuthHeaders(to request: inout URLRequest, config: CloudSyncConfig) {
        let key = config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        request.setValue(key, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
    }
}
