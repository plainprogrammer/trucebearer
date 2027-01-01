require "rails_helper"
require_relative "../support/deploy_config"

# Issue #30: Kamal deploys to a home-lab VM behind a Cloudflare tunnel. The tunnel ends TLS and sends plain http to port 80,
# so kamal-proxy must not do SSL itself. The host name and the live-update origins come from the
# environment of the machine that runs bin/kamal, and the SQLite files live on a volume that outlives the container.
RSpec.describe "The Kamal deploy configuration" do
  let(:host) { "play.example.org" }
  let(:deploy_env) { { "TRUCEBEARER_HOST" => host } }
  let(:deploy) { DeployConfig.load(deploy_env) }

  describe "kamal-proxy" do
    it "does no SSL of its own, because the tunnel ends it" do
      expect(deploy.dig("proxy", "ssl")).to be(false)
    end

    it "answers for the host name in TRUCEBEARER_HOST" do
      expect(deploy.dig("proxy", "host")).to eq(host)
      expect(DeployConfig.load("TRUCEBEARER_HOST" => "other.example.net").dig("proxy", "host")).to eq("other.example.net")
    end

    it "checks health at /up, which the app leaves open to plain http and any Host header" do
      expect(deploy.dig("proxy", "healthcheck", "path")).to eq("/up")
    end

    it "refuses to render without TRUCEBEARER_HOST, rather than serving every host name" do
      expect { DeployConfig.load({}) }.to raise_error(KeyError, /TRUCEBEARER_HOST/)
    end

    it "refuses to render with a blank TRUCEBEARER_HOST too, which would leave kamal-proxy without a host" do
      [ "", "  " ].each do |blank|
        expect { DeployConfig.load("TRUCEBEARER_HOST" => blank) }.to raise_error(KeyError, /TRUCEBEARER_HOST is blank/)
      end
    end

    it "trims stray spaces from TRUCEBEARER_HOST, which would make the app turn every page away" do
      padded = DeployConfig.load("TRUCEBEARER_HOST" => " play.example.org\n")

      expect(padded.dig("proxy", "host")).to eq("play.example.org")
      expect(padded.dig("env", "clear", "TRUCEBEARER_HOST")).to eq("play.example.org")
      expect(padded.dig("env", "clear", "TRUCEBEARER_CABLE_ORIGINS")).to eq("https://play.example.org")
    end
  end

  describe "the container's environment" do
    it "gets the host name, in the clear" do
      expect(deploy.dig("env", "clear", "TRUCEBEARER_HOST")).to eq(host)
    end

    it "gets the live-update origins, which default to the host's own address and can be overridden" do
      expect(deploy.dig("env", "clear", "TRUCEBEARER_CABLE_ORIGINS")).to eq("https://#{host}")

      overridden = DeployConfig.load(deploy_env.merge("TRUCEBEARER_CABLE_ORIGINS" => "https://a.example https://b.example"))
      expect(overridden.dig("env", "clear", "TRUCEBEARER_CABLE_ORIGINS")).to eq("https://a.example https://b.example")
    end

    it "treats a blank TRUCEBEARER_CABLE_ORIGINS as unset, so the default holds" do
      blank = DeployConfig.load(deploy_env.merge("TRUCEBEARER_CABLE_ORIGINS" => " "))

      expect(blank.dig("env", "clear", "TRUCEBEARER_CABLE_ORIGINS")).to eq("https://#{host}")
    end

    it "reads the time zone and the in-Puma job runner as clear settings" do
      expect(deploy.dig("env", "clear")).to include("TRUCEBEARER_TIME_ZONE", "SOLID_QUEUE_IN_PUMA" => true)
    end

    it "keeps the master key and the mail password secret, with no value in the file" do
      expect(deploy.dig("env", "secret")).to contain_exactly("RAILS_MASTER_KEY", "TRUCEBEARER_SMTP_PASSWORD")
      expect(deploy.dig("env", "clear")).not_to include("RAILS_MASTER_KEY", "TRUCEBEARER_SMTP_PASSWORD")
    end

    it "passes the invite-only setting in the clear, as the deploy machine has it" do
      expect(deploy.dig("env", "clear", "TRUCEBEARER_INVITE_ONLY")).to eq("")
      expect(DeployConfig.load(deploy_env.merge("TRUCEBEARER_INVITE_ONLY" => "true")).dig("env", "clear", "TRUCEBEARER_INVITE_ONLY")).to eq("true")
    end

    it "takes the secrets from the deploy machine, never from a literal in .kamal/secrets" do
      lines = File.readlines(Rails.root.join(".kamal/secrets")).reject { |line| line.strip.start_with?("#") }.join

      expect(lines).to match(/^TRUCEBEARER_SMTP_PASSWORD=\$TRUCEBEARER_SMTP_PASSWORD$/) # Kamal stops on a secret .kamal/secrets does not name
      expect(lines).to match(/^RAILS_MASTER_KEY=\$\(cat config\/master\.key\)$/)
    end
  end

  describe "the About page's settings" do
    names = %w[TRUCEBEARER_MODIFICATIONS TRUCEBEARER_MODIFIED_ON TRUCEBEARER_OPERATOR_CONTACT TRUCEBEARER_SOURCE_URL]

    it "passes each as a clear value and none as a secret" do
      set = DeployConfig.load(deploy_env.merge(names.to_h { |name| [ name, " value of #{name} " ] }))

      names.each do |name|
        expect(set.dig("env", "clear", name)).to eq("value of #{name}")
        expect(set.dig("env", "secret")).not_to include(name)
      end
    end

    it "renders an empty string for each when unset" do
      names.each { |name| expect(deploy.dig("env", "clear", name)).to eq("") }
    end

    it "carries a hostile value through unchanged, apart from squished whitespace" do
      hostile = "say \"hi\" \\ back: #1 100% {{x}} ${HOME} <b> & more\nnew   line"
      rendered = DeployConfig.load(deploy_env.merge("TRUCEBEARER_MODIFICATIONS" => hostile))

      expect(rendered.dig("env", "clear", "TRUCEBEARER_MODIFICATIONS")).to eq(hostile.split.join(" "))
    end

    it "keeps the build-argument example for a local build commented out" do
      expect(File.read(DeployConfig::PATH)).to match(/^\s*#\s+TRUCEBEARER_VERSION:/)
    end
  end

  describe "the operator's policy addresses" do
    names = %w[TRUCEBEARER_PRIVACY_URL TRUCEBEARER_TERMS_URL]

    it "passes each as a clear value, squished, and never as a secret" do
      set = DeployConfig.load(deploy_env.merge(names.to_h { |name| [ name, " https://example.org/#{name} \n" ] }))

      names.each do |name|
        expect(set.dig("env", "clear", name)).to eq("https://example.org/#{name}")
        expect(set.dig("env", "secret")).not_to include(name)
      end
    end

    it "renders an empty string for each when unset, so the app links nothing" do
      names.each { |name| expect(deploy.dig("env", "clear", name)).to eq("") }
    end
  end

  describe "the sign-in mail settings" do
    names = %w[TRUCEBEARER_SMTP_ADDRESS TRUCEBEARER_MAIL_FROM TRUCEBEARER_SMTP_PORT TRUCEBEARER_SMTP_USERNAME TRUCEBEARER_PASSKEY_ORIGIN]

    it "passes each as a clear value, squished, and none as a secret" do
      set = DeployConfig.load(deploy_env.merge(names.to_h { |name| [ name, " value of #{name} " ] }))

      names.each do |name|
        expect(set.dig("env", "clear", name)).to eq("value of #{name}")
        expect(set.dig("env", "secret")).not_to include(name)
      end
    end

    it "renders an empty string for each when unset, so the app treats it as not given" do
      names.each { |name| expect(deploy.dig("env", "clear", name)).to eq("") }
    end

    it "passes the password as a secret and never as a clear value" do
      expect(deploy.dig("env", "secret")).to include("TRUCEBEARER_SMTP_PASSWORD")
      expect(File.read(DeployConfig::PATH)).not_to match(/^\s+TRUCEBEARER_SMTP_PASSWORD:/)
    end
  end

  describe "the native app setting" do
    it "passes TRUCEBEARER_IOS_APP_ID as a clear value, squished, and never as a secret" do
      set = DeployConfig.load(deploy_env.merge("TRUCEBEARER_IOS_APP_ID" => "  ABCDE12345.app.trucebearer.ios \n"))

      expect(set.dig("env", "clear", "TRUCEBEARER_IOS_APP_ID")).to eq("ABCDE12345.app.trucebearer.ios")
      expect(set.dig("env", "secret")).not_to include("TRUCEBEARER_IOS_APP_ID")
    end

    it "renders an empty string when unset, which the app treats as naming no app" do
      expect(deploy.dig("env", "clear", "TRUCEBEARER_IOS_APP_ID")).to eq("")
    end
  end

  describe "storage" do
    it "mounts a named volume at storage/, where Rails keeps its databases" do
      expect(deploy["volumes"]).to include("web_storage:/rails/storage")
    end

    it "keeps the four production databases (app, cache, queue, cable) under storage/" do
      database = YAML.safe_load(ERB.new(File.read(Rails.root.join("config/database.yml"))).result, aliases: true)
      paths = database.fetch("production").transform_values { |entry| entry.fetch("database") }

      expect(paths.keys).to contain_exactly("primary", "cache", "queue", "cable")
      expect(paths.values).to all(start_with("storage/"))
    end
  end

  # The tunnel's client runs on the VM as a Kamal accessory, on the same Docker network as kamal-proxy, so the tunnel's service
  # is http://kamal-proxy:80 and nothing has to reach the VM from the LAN. Its only setting is the tunnel token, a secret.
  describe "the Cloudflare tunnel client" do
    let(:tunnel) { deploy.dig("accessories", "cloudflared") }

    it "runs Cloudflare's own image, pinned to a release rather than latest" do
      expect(tunnel["image"]).to match(%r{\Acloudflare/cloudflared:\d{4}\.\d+\.\d+\z})
    end

    it "runs on the app's own server, through the web role, so no address is written in the file" do
      expect(tunnel["roles"]).to eq([ "web" ])
      expect(tunnel).not_to include("host", "hosts")
    end

    it "runs the remotely managed tunnel without updating itself, since Kamal pins the version" do
      expect(tunnel["cmd"]).to eq("tunnel --no-autoupdate run")
    end

    it "joins Kamal's default network, where kamal-proxy is, and publishes no port" do
      expect(tunnel).not_to include("network", "port", "options")
    end

    it "takes the tunnel token as a secret, from the deploy machine, never from a literal" do
      expect(tunnel.dig("env", "secret")).to eq([ "TUNNEL_TOKEN" ])
      expect(tunnel.dig("env")).not_to include("clear")

      lines = File.readlines(Rails.root.join(".kamal/secrets")).reject { |line| line.strip.start_with?("#") }.join
      expect(lines).to match(/^TUNNEL_TOKEN=\$TUNNEL_TOKEN$/)
    end
  end

  # Issue #54: the app is deployed from the image the Web image job publishes for a tag, never built on the deploy machine. Kamal
  # always logs in to a registry that is not on localhost, even to pull a public image, so the login is read from the deploy
  # machine's environment through .kamal/secrets.
  describe "the registry and the image" do
    let(:secret_lines) { File.readlines(Rails.root.join(".kamal/secrets")).reject { |line| line.strip.start_with?("#") }.join }

    it "pulls the published image from ghcr.io, under the repository's own name" do
      expect(deploy["image"]).to eq("plainprogrammer/trucebearer")
      expect(deploy.dig("registry", "server")).to eq("ghcr.io")
    end

    it "names the image the Web image job publishes, ghcr.io/<owner>/<repo>" do
      workflow = Rails.root.join("../.github/workflows/web-image.yml")
      skip "the workflow is outside this folder" unless workflow.exist?

      expect(workflow.read).to include("images: ghcr.io/${{ github.repository }}")
      expect("#{deploy.dig('registry', 'server')}/#{deploy['image']}").to eq("ghcr.io/plainprogrammer/trucebearer")
    end

    it "takes the registry user name and token as secrets from the deploy machine, with no value in the file" do
      expect(deploy.dig("registry", "username")).to eq([ "KAMAL_REGISTRY_USERNAME" ])
      expect(deploy.dig("registry", "password")).to eq([ "KAMAL_REGISTRY_PASSWORD" ])
      expect(secret_lines).to match(/^KAMAL_REGISTRY_USERNAME=\$KAMAL_REGISTRY_USERNAME$/)
      expect(secret_lines).to match(/^KAMAL_REGISTRY_PASSWORD=\$KAMAL_REGISTRY_PASSWORD$/)
    end

    it "starts no registry of its own on the deploy machine" do
      expect(deploy.dig("registry", "server")).not_to start_with("localhost")
    end

    it "has no active build arguments, remote builder or build secrets, so nothing is built from the deploy file alone" do
      expect(deploy["builder"]).not_to include("args", "remote", "secrets")
    end
  end
end
