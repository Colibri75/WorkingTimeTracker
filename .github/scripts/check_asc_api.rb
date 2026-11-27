# Prüft vor dem Bauen, ob der API-Schlüssel und die Einstellungen bei Apple passen,
# und gibt Apples Antworten lesbar aus. Erwartet zusätzlich BUNDLE_ID und DEVELOPMENT_TEAM.
require_relative "asc"

bundle_id = ENV.fetch("BUNDLE_ID")

if ENV["JWT_ONLY"]
  puts ASC.token
  exit 0
end

problems = []

# 1. App in App Store Connect
status, body = ASC.request(:get, "/v1/apps?filter%5BbundleId%5D=#{bundle_id}")
case status
when 200
  app = Array(body["data"]).first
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

# 2. Bundle-ID im Developer-Portal
status, record, body = ASC.find_bundle_id(bundle_id)
case status
when 200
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

# 3. Zertifikate lesen (dasselbe Recht wird zum Signieren gebraucht)
status, _ = ASC.request(:get, "/v1/certificates?limit=1")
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
