# Meldet sich mit dem API-Schlüssel bei App Store Connect an und gibt Apples Antwort lesbar aus.
# Secrets werden nicht ausgegeben. Erwartet ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH und BUNDLE_ID.
require "openssl"
require "base64"
require "json"
require "net/http"

def b64url(data)
  Base64.urlsafe_encode64(data, padding: false)
end

def jwt(key_id:, issuer_id:, key_path:)
  key = OpenSSL::PKey::EC.new(File.read(key_path))
  now = Time.now.to_i
  header = { alg: "ES256", kid: key_id, typ: "JWT" }
  payload = { iss: issuer_id, iat: now, exp: now + 600, aud: "appstoreconnect-v1" }
  signing_input = "#{b64url(header.to_json)}.#{b64url(payload.to_json)}"
  der = key.sign(OpenSSL::Digest.new("SHA256"), signing_input)
  # ES256 verlangt die Signatur als r||s mit je 32 Byte statt DER.
  r, s = OpenSSL::ASN1.decode(der).value.map do |n|
    n.value.to_s(2).b.rjust(32, "\x00".b)
  end
  "#{signing_input}.#{b64url(r + s)}"
end

token = jwt(key_id: ENV.fetch("ASC_KEY_ID"), issuer_id: ENV.fetch("ASC_ISSUER_ID"),
            key_path: ENV.fetch("ASC_KEY_PATH"))
bundle_id = ENV.fetch("BUNDLE_ID")

if ENV["JWT_ONLY"]
  puts token
  exit 0
end

uri = URI("https://api.appstoreconnect.apple.com/v1/apps?filter%5BbundleId%5D=#{bundle_id}")
request = Net::HTTP::Get.new(uri, "Authorization" => "Bearer #{token}")
response = Net::HTTP.start(uri.host, uri.port, use_ssl: true) { |http| http.request(request) }
body = JSON.parse(response.body) rescue {}
Array(body["errors"]).each do |error|
  puts "Apple meldet: #{error['code']} – #{error['title']}: #{error['detail']}"
end

case response.code.to_i
when 200
  apps = body.fetch("data", [])
  if apps.empty?
    puts "::error::Anmeldung bei App Store Connect klappt, aber es gibt keine App mit der Bundle-ID #{bundle_id}. " \
         "Bitte in App Store Connect unter Apps → + → Neue App anlegen."
    exit 1
  end
  puts "Anmeldung bei App Store Connect erfolgreich. App gefunden: #{apps.first.dig('attributes', 'name')}"
when 401
  puts "::error::Apple lehnt den API-Schlüssel ab (401). Schlüssel-ID, Issuer-ID und .p8-Datei gehören nicht zusammen, " \
       "der Schlüssel wurde widerrufen oder es ist ein individueller Schlüssel statt eines Teamschlüssels."
  exit 1
when 403
  puts "::error::Der API-Schlüssel ist gültig, hat aber nicht genug Rechte (403). Bitte einen Teamschlüssel mit der Rolle Admin verwenden."
  exit 1
else
  puts "::error::Unerwartete Antwort von App Store Connect: HTTP #{response.code}"
  exit 1
end
