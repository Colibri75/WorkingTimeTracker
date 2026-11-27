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

def get(path, token)
  uri = URI("https://api.appstoreconnect.apple.com#{path}")
  request = Net::HTTP::Get.new(uri, "Authorization" => "Bearer #{token}")
  response = Net::HTTP.start(uri.host, uri.port, use_ssl: true) { |http| http.request(request) }
  body = JSON.parse(response.body) rescue {}
  Array(body["errors"]).each do |error|
    puts "  Apple meldet: #{error['code']} – #{error['title']}: #{error['detail']}"
  end
  [response.code.to_i, body]
end

problems = []

# 1. App in App Store Connect
status, body = get("/v1/apps?filter%5BbundleId%5D=#{bundle_id}", token)
case status
when 200
  app = body.fetch("data", []).first
  if app
    puts "✓ Anmeldung bei App Store Connect klappt. App gefunden: #{app.dig('attributes', 'name')}"
  else
    problems << "Es gibt in App Store Connect keine App mit der Bundle-ID #{bundle_id}. Bitte unter Apps → + → Neue App anlegen."
  end
when 401
  puts "::error::Apple lehnt den API-Schlüssel ab (401). Schlüssel-ID, Issuer-ID und .p8-Datei gehören nicht zusammen, " \
       "der Schlüssel wurde widerrufen oder es ist ein individueller Schlüssel statt eines Teamschlüssels."
  exit 1
else
  problems << "App-Abfrage: unerwartete Antwort HTTP #{status}."
end

# 2. Bundle-ID im Developer-Portal (braucht Zugriff auf Zertifikate, IDs und Profile)
status, body = get("/v1/bundleIds?filter%5Bidentifier%5D=#{bundle_id}&include=bundleIdCapabilities&limit=200", token)
case status
when 200
  record = body.fetch("data", []).find { |b| b.dig("attributes", "identifier") == bundle_id }
  if record.nil?
    problems << "Die Bundle-ID #{bundle_id} ist im Developer-Portal nicht registriert (Identifiers → + → App IDs)."
  else
    puts "✓ Bundle-ID #{bundle_id} ist registriert."
    team = ENV["DEVELOPMENT_TEAM"].to_s
    seed = record.dig("attributes", "seedId").to_s
    if !team.empty? && !seed.empty?
      if team == seed
        puts "✓ APPLE_TEAM_ID passt zum Team des API-Schlüssels."
      else
        problems << "APPLE_TEAM_ID gehört nicht zum Team des API-Schlüssels. Die richtige Team-ID steht auf " \
                    "developer.apple.com unter Account → Membership details."
      end
    end
    capabilities = Array(body["included"]).map { |c| c.dig("attributes", "capabilityType") }
    puts "  Aktivierte Capabilities: #{capabilities.empty? ? 'keine' : capabilities.join(', ')}"
    problems << "Bei der Bundle-ID fehlt die Capability iCloud." unless capabilities.include?("ICLOUD")
    problems << "Bei der Bundle-ID fehlt die Capability Push Notifications." unless capabilities.include?("PUSH_NOTIFICATIONS")
  end
when 403
  problems << "Der API-Schlüssel darf keine Zertifikate, IDs und Profile verwalten (403). Bitte einen Teamschlüssel mit der Rolle Admin anlegen."
else
  problems << "Bundle-ID-Abfrage: unerwartete Antwort HTTP #{status}."
end

# 3. Zertifikate lesen (dasselbe Recht, das Xcode zum automatischen Signieren braucht)
status, _ = get("/v1/certificates?limit=1", token)
if status == 200
  puts "✓ Der API-Schlüssel darf Zertifikate verwalten."
elsif status == 403
  problems << "Der API-Schlüssel darf keine Zertifikate verwalten (403). Bitte einen Teamschlüssel mit der Rolle Admin anlegen."
end

if problems.empty?
  puts "Alle Prüfungen bestanden."
else
  problems.uniq.each { |p| puts "::error::#{p}" }
  exit 1
end
