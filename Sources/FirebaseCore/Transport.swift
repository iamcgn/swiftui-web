#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Hands a request to Firebase's services and returns the reply's body and status. Tests put one
/// in its place; nothing they run reaches a real project.
package protocol _FirebaseTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, Int)
}

struct URLSessionFirebaseTransport: _FirebaseTransport {
    func send(_ request: URLRequest) async throws -> (Data, Int) {
        try await withCheckedThrowingContinuation { continuation in
            URLSession.shared.dataTask(with: request) { data, response, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: (data ?? Data(), (response as? HTTPURLResponse)?.statusCode ?? 0))
                }
            }.resume()
        }
    }
}

/// A JSON request to one of Firebase's REST services, and its reply as JSON.
package enum _FirebaseREST {
    package struct Failure: Error, Sendable {
        package let status: Int
        /// The service's error message (`error.message`), such as `EMAIL_EXISTS`.
        package let message: String
        package let body: Data
    }

    package static func json(
        _ method: String, _ url: URL, body: [String: Any]? = nil, form: String? = nil, bearer: String? = nil
    ) async throws -> [String: Any] {
        var request = URLRequest(url: url)
        request.httpMethod = method
        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        } else if let form {
            request.httpBody = Data(form.utf8)
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        }
        if let bearer { request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization") }
        let (data, status) = try await FirebaseApp._transport.send(request)
        let object = data.isEmpty ? nil : try? JSONSerialization.jsonObject(with: data)
        guard (200..<300).contains(status) else {
            let error = (object as? [String: Any])?["error"] as? [String: Any]
            throw Failure(status: status, message: error?["message"] as? String ?? error?["status"] as? String ?? "HTTP \(status)", body: data)
        }
        if let dictionary = object as? [String: Any] { return dictionary }
        if let array = object as? [Any] { return ["items": array] }
        return [:]
    }

    /// `value` escaped for a URL's query or a form body.
    package static func escaped(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}
