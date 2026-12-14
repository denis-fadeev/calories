import Foundation

struct MealReferencePhoto: Codable, Sendable {
    struct Credit: Codable, Sendable {
        let page: URL
        let author: String?
        let license: String
        let licenseURL: URL
    }

    let filename: String
    let directURL: URL?

    init?(address: String) {
        guard address.utf8.count <= 2_048, let url = URL(string: address),
              Self.isPublicHTTPS(url) else { return nil }

        if url.host == "commons.wikimedia.org", url.path.hasPrefix("/wiki/File:") {
            self.filename = String(url.path.dropFirst("/wiki/File:".count)).replacingOccurrences(of: " ", with: "_")
            self.directURL = nil
        } else if url.host == "upload.wikimedia.org", url.path.hasPrefix("/wikipedia/commons/") {
            let path = url.pathComponents
            let isThumbnail = path.count == 8 && path[3] == "thumb"
            guard isThumbnail || path.count == 6 else { return nil }
            self.filename = isThumbnail ? path[6] : url.lastPathComponent
            self.directURL = url
        } else {
            return nil
        }

        guard !filename.contains("/"), filename.count <= 250,
              ["jpg", "jpeg", "png", "webp"].contains((filename as NSString).pathExtension.lowercased()) else { return nil }
    }

    func matchingThumbnail(_ address: String?) -> Self {
        guard let address, let thumbnail = Self(address: address), thumbnail.filename == filename,
              thumbnail.directURL?.path.hasPrefix("/wikipedia/commons/thumb/") == true else { return self }
        return thumbnail
    }

    func download(capturedAt: Date) async throws -> (data: Data, credit: Credit)? {
        var api = URLComponents()
        api.scheme = "https"
        api.host = "commons.wikimedia.org"
        api.path = "/w/api.php"
        api.queryItems = [
            .init(name: "action", value: "query"), .init(name: "titles", value: "File:" + filename),
            .init(name: "prop", value: "imageinfo"), .init(name: "format", value: "json"),
            .init(name: "formatversion", value: "2"),
            .init(name: "iiprop", value: "url|extmetadata"), .init(name: "iiurlwidth", value: "330"),
            .init(name: "iiextmetadatafilter", value: "Artist|Attribution|LicenseShortName|LicenseUrl|AttributionRequired")
        ]
        guard let apiURL = api.url else { return nil }
        let response = try JSONDecoder().decode(CommonsResponse.self, from: await Self.fetch(apiURL, maxBytes: 64 * 1_024))
        guard let info = response.query?.pages.first?.imageinfo?.first, let credit = info.credit,
              let canonical = Self(address: info.url), canonical.filename == filename else { return nil }
        // Use the site's small direct image. Fall back to a matched search thumbnail or the file itself.
        let thumbnail = canonical.matchingThumbnail(info.thumburl)
        let searchThumbnail = canonical.matchingThumbnail(directURL?.absoluteString)
        guard let imageURL = (thumbnail.directURL != canonical.directURL
                              ? thumbnail.directURL : searchThumbnail.directURL) else { return nil }
        let data = try await Self.fetch(imageURL, maxBytes: 4 * 1_024 * 1_024, imageOnly: true)
        let attachment = try PhotoAttachment.prepare(data: data, filename: filename, capturedAt: capturedAt, maxPixelSize: 330)
        return (attachment.thumbnail, credit)
    }

    private static func isPublicHTTPS(_ url: URL) -> Bool {
        url.scheme == "https" && url.user == nil && url.password == nil && (url.port == nil || url.port == 443)
    }

    private static func fetch(_ url: URL, maxBytes: Int, imageOnly: Bool = false) async throws -> Data {
        var request = URLRequest(url: url, timeoutInterval: 7)
        request.setValue("Calories/0.1 (iOS meal diary)", forHTTPHeaderField: "User-Agent")
        let (bytes, response) = try await URLSession.shared.bytes(for: request, delegate: NoRedirects())
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              response.expectedContentLength <= Int64(maxBytes),
              !imageOnly || response.mimeType?.hasPrefix("image/") == true else { throw URLError(.badServerResponse) }
        var data = Data()
        for try await byte in bytes {
            guard data.count < maxBytes else { throw URLError(.dataLengthExceedsMaximum) }
            data.append(byte)
        }
        return data
    }

    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    private struct CommonsResponse: Decodable {
        struct Query: Decodable { let pages: [Page] }
        struct Page: Decodable { let imageinfo: [ImageInfo]? }
        struct ImageInfo: Decodable {
            struct Metadata: Decodable { let value: String }
            let url: String
            let thumburl: String?
            let descriptionurl: URL
            let extmetadata: [String: Metadata]

            var credit: Credit? {
                guard let license = extmetadata["LicenseShortName"]?.value,
                      let licenseAddress = extmetadata["LicenseUrl"]?.value,
                      let licenseURL = URL(string: licenseAddress.replacingOccurrences(of: "http://", with: "https://")),
                      licenseURL.host == "creativecommons.org", isPublicHTTPS(licenseURL),
                      descriptionurl.host == "commons.wikimedia.org", isPublicHTTPS(descriptionurl) else { return nil }
                let needsAuthor = licenseURL.path.hasPrefix("/licenses/by/") || licenseURL.path.hasPrefix("/licenses/by-sa/")
                guard needsAuthor || licenseURL.path.hasPrefix("/publicdomain/") else { return nil }
                let author = (extmetadata["Attribution"] ?? extmetadata["Artist"])?.value
                    .replacingOccurrences(of: "<[^>]*>", with: "", options: .regularExpression)
                    .replacingOccurrences(of: "&amp;", with: "&")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if needsAuthor || extmetadata["AttributionRequired"]?.value == "true" {
                    guard let author, !author.isEmpty else { return nil }
                }
                return Credit(page: descriptionurl, author: author, license: license, licenseURL: licenseURL)
            }
        }
        let query: Query?
    }
}
