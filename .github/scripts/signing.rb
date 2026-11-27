# Legt für einen Pipeline-Lauf ein Apple-Distribution-Zertifikat und ein App-Store-Profil an
# und löscht beides danach wieder. So braucht xcodebuild keinen Zugriff aufs Developer-Portal,
# den es mit einem API-Schlüssel für Apps mit iCloud nicht bekommt.
#
#   ruby signing.rb setup    # erwartet BUNDLE_ID, SIGNING_DIR, GITHUB_ENV
#   ruby signing.rb cleanup  # erwartet CI_PROFILE_ID und/oder CI_CERT_ID
require_relative "asc"
require "fileutils"

def export_env(key, value)
  File.open(ENV.fetch("GITHUB_ENV"), "a") { |f| f.puts "#{key}=#{value}" }
end

def fail!(message)
  puts "::error::#{message}"
  exit 1
end

def setup
  bundle_id = ENV.fetch("BUNDLE_ID")
  dir = ENV.fetch("SIGNING_DIR")
  FileUtils.mkdir_p(dir)

  # 1. Schlüsselpaar und Zertifikatsanfrage erzeugen
  key = OpenSSL::PKey::RSA.new(2048)
  csr = OpenSSL::X509::Request.new
  csr.version = 0
  csr.subject = OpenSSL::X509::Name.parse("/CN=Zeitkonto CI")
  csr.public_key = key
  csr.sign(key, OpenSSL::Digest.new("SHA256"))
  File.write(File.join(dir, "dist.key"), key.to_pem)
  File.chmod(0o600, File.join(dir, "dist.key"))

  # 2. Zertifikat bei Apple anlegen
  status, body = ASC.request(:post, "/v1/certificates", {
    data: { type: "certificates", attributes: { certificateType: "DISTRIBUTION", csrContent: csr.to_pem } },
  })
  unless status == 201
    fail!("Das Apple-Distribution-Zertifikat konnte nicht angelegt werden (HTTP #{status}). Gibt es schon zu viele, " \
          "bitte alte unter developer.apple.com → Certificates widerrufen.")
  end
  cert_id = body.dig("data", "id")
  export_env("CI_CERT_ID", cert_id)
  File.binwrite(File.join(dir, "dist.cer"), Base64.decode64(body.dig("data", "attributes", "certificateContent")))
  puts "✓ Zertifikat angelegt."

  # 3. App-Store-Profil für die Bundle-ID anlegen
  status, record, _ = ASC.find_bundle_id(bundle_id)
  fail!("Die Bundle-ID #{bundle_id} wurde nicht gefunden (HTTP #{status}).") unless record

  name = "Zeitkonto CI #{ENV.fetch('GITHUB_RUN_NUMBER', '0')}-#{ENV.fetch('GITHUB_RUN_ATTEMPT', '1')}"
  status, body = ASC.request(:post, "/v1/profiles", {
    data: {
      type: "profiles",
      attributes: { name: name, profileType: "IOS_APP_STORE" },
      relationships: {
        bundleId: { data: { type: "bundleIds", id: record["id"] } },
        certificates: { data: [{ type: "certificates", id: cert_id }] },
      },
    },
  })
  fail!("Das App-Store-Profil konnte nicht angelegt werden (HTTP #{status}).") unless status == 201
  export_env("CI_PROFILE_ID", body.dig("data", "id"))

  uuid = body.dig("data", "attributes", "uuid")
  content = Base64.decode64(body.dig("data", "attributes", "profileContent"))
  File.binwrite(File.join(dir, "profile.mobileprovision"), content)
  ["~/Library/MobileDevice/Provisioning Profiles", "~/Library/Developer/Xcode/UserData/Provisioning Profiles"].each do |d|
    path = File.expand_path(d)
    FileUtils.mkdir_p(path)
    File.binwrite(File.join(path, "#{uuid}.mobileprovision"), content)
  end
  export_env("PROFILE_NAME", name)
  puts "✓ Profil „#{name}“ angelegt."
end

def cleanup
  profile_id = ENV["CI_PROFILE_ID"].to_s
  cert_id = ENV["CI_CERT_ID"].to_s
  unless profile_id.empty?
    status, _ = ASC.request(:delete, "/v1/profiles/#{profile_id}")
    puts status == 204 ? "✓ Profil gelöscht." : "::warning::Profil konnte nicht gelöscht werden (HTTP #{status})."
  end
  unless cert_id.empty?
    status, _ = ASC.request(:delete, "/v1/certificates/#{cert_id}")
    puts status == 204 ? "✓ Zertifikat widerrufen." : "::warning::Zertifikat konnte nicht widerrufen werden (HTTP #{status}). " \
                                                         "Bitte unter developer.apple.com → Certificates von Hand widerrufen."
  end
end

case ARGV[0]
when "setup" then setup
when "cleanup" then cleanup
else
  warn "Aufruf: ruby signing.rb setup|cleanup"
  exit 2
end
