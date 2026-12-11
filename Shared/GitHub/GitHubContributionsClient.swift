import Foundation

/// Loads a user's public contribution calendar from github.com. No token is needed:
/// it reads the same page the calendar on a GitHub profile comes from.
struct GitHubContributionsClient: Sendable {
    enum FetchError: Error, Equatable {
        case invalidLogin
        case userNotFound
        case badResponse(status: Int)
        case unreadablePage
    }

    var session: URLSession = .shared

    /// The GitHub login the widget uses until someone picks another one.
    static let defaultLogin = "mrnh"

    /// GitHub logins: letters, digits and single hyphens, at most 39 characters,
    /// not starting or ending with a hyphen.
    static func isValidLogin(_ login: String) -> Bool {
        login.count <= 39
            && login.range(of: #"^[A-Za-z0-9](?:[A-Za-z0-9]|-(?=[A-Za-z0-9]))*$"#, options: .regularExpression) != nil
    }

    /// Trims spaces and a leading "@" from what someone typed.
    static func normalizedLogin(_ input: String) -> String {
        var login = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if login.hasPrefix("@") { login.removeFirst() }
        return login
    }

    static func contributionsURL(for login: String) -> URL? {
        guard isValidLogin(login) else { return nil }
        return URL(string: "https://github.com/users/\(login)/contributions")
    }

    func fetchCalendar(for login: String) async throws -> ContributionCalendar {
        guard let url = Self.contributionsURL(for: login) else { throw FetchError.invalidLogin }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("text/html", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 404 { throw FetchError.userNotFound }
        guard (200..<300).contains(status) else { throw FetchError.badResponse(status: status) }
        guard let html = String(data: data, encoding: .utf8),
              let calendar = try? ContributionCalendarParser.parse(html) else {
            throw FetchError.unreadablePage
        }
        return calendar
    }
}
