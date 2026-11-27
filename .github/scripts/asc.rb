# Kleiner Client für die App Store Connect API.
# Liest ASC_KEY_ID, ASC_ISSUER_ID und ASC_KEY_PATH aus der Umgebung. Gibt keine Secrets aus.
require "openssl"
require "base64"
require "json"
require "net/http"

module ASC
  module_function

  def b64url(data)
    Base64.urlsafe_encode64(data, padding: false)
  end

  # JSON Web Token nach Apples Vorgaben (ES256, 10 Minuten gültig).
  def token
    @token ||= begin
      key = OpenSSL::PKey::EC.new(File.read(ENV.fetch("ASC_KEY_PATH")))
      now = Time.now.to_i
      header = { alg: "ES256", kid: ENV.fetch("ASC_KEY_ID"), typ: "JWT" }
      payload = { iss: ENV.fetch("ASC_ISSUER_ID"), iat: now, exp: now + 600, aud: "appstoreconnect-v1" }
      signing_input = "#{b64url(header.to_json)}.#{b64url(payload.to_json)}"
      der = key.sign(OpenSSL::Digest.new("SHA256"), signing_input)
      # ES256 verlangt die Signatur als r||s mit je 32 Byte statt DER.
      r, s = OpenSSL::ASN1.decode(der).value.map { |n| n.value.to_s(2).b.rjust(32, "\x00".b) }
      "#{signing_input}.#{b64url(r + s)}"
    end
  end

  # Gibt [HTTP-Status, geparste Antwort] zurück und druckt Apples Fehlermeldungen.
  def request(method, path, body = nil)
    uri = URI("https://api.appstoreconnect.apple.com#{path}")
    klass = { get: Net::HTTP::Get, post: Net::HTTP::Post, delete: Net::HTTP::Delete }.fetch(method)
    req = klass.new(uri, "Authorization" => "Bearer #{token}", "Content-Type" => "application/json")
    req.body = JSON.generate(body) if body
    res = Net::HTTP.start(uri.host, uri.port, use_ssl: true) { |http| http.request(req) }
    parsed = res.body.to_s.empty? ? {} : (JSON.parse(res.body) rescue {})
    Array(parsed["errors"]).each do |error|
      puts "  Apple meldet: #{error['code']} – #{error['title']}: #{error['detail']}"
    end
    [res.code.to_i, parsed]
  end

  def find_bundle_id(identifier)
    status, body = request(:get, "/v1/bundleIds?filter%5Bidentifier%5D=#{identifier}&include=bundleIdCapabilities&limit=200")
    record = status == 200 ? Array(body["data"]).find { |b| b.dig("attributes", "identifier") == identifier } : nil
    [status, record, body]
  end
end
