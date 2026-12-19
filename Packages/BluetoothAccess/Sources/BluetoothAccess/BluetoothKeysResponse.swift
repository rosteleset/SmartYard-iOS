import Foundation

public enum BluetoothKeysResponse {
    public enum Failure: Error {
        case accessDenied
        case invalidResponse
    }

    private struct Item: Decodable { let key: String }

    private struct Payload: Decodable {
        let code: Int?
        let data: [Item]
    }

    public static func keys(status: Int, data: Data) throws -> [String] {
        switch status {
        case 204: return []
        case 401, 403, 404, 410, 422, 424: throw Failure.accessDenied
        case 200: break
        default: throw Failure.invalidResponse
        }
        guard let payload = try? JSONDecoder().decode(Payload.self, from: data),
              payload.code == nil || payload.code == 200,
              payload.data.allSatisfy({ !$0.key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            throw Failure.invalidResponse
        }
        return payload.data.map(\.key)
    }
}
