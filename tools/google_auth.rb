require "base64"
require "digest"
require "fileutils"
require "json"
require "net/http"
require "securerandom"
require "socket"

# デスクトップアプリ用の OAuth 認証。dir に client_secret.json（Google Cloud で作った鍵）を置くと、token.json を同じ所に保存する。
class GoogleAuth
  def initialize(dir:, scope:)
    @scope = scope
    @client_path = "#{dir}/client_secret.json"
    @token_path = "#{dir}/token.json"
  end

  def authorize
    server = TCPServer.new("127.0.0.1", 0)
    redirect_uri = "http://127.0.0.1:#{server.addr[1]}"
    state = SecureRandom.urlsafe_base64(32)
    verifier = SecureRandom.urlsafe_base64(64)
    yield authorization_url(redirect_uri:, state:, verifier:)

    code = receive_code(server, state)
    token = request_token(grant_type: "authorization_code", code:, redirect_uri:, code_verifier: verifier)
    save(token.fetch("refresh_token"))
  ensure
    server&.close
  end

  def access_token
    raise "認証していない。先に tools/youtube-auth を実行すること" unless File.exist?(@token_path)

    refresh_token = JSON.parse(File.read(@token_path)).fetch("refresh_token")
    request_token(grant_type: "refresh_token", refresh_token:).fetch("access_token")
  end

  private

  def client
    @client ||= begin
      raise "#{@client_path} がない。Google Cloud でデスクトップアプリ用の OAuth クライアントを作って置くこと" unless File.exist?(@client_path)

      JSON.parse(File.read(@client_path)).fetch("installed")
    end
  end

  def authorization_url(redirect_uri:, state:, verifier:)
    challenge = Base64.urlsafe_encode64(Digest::SHA256.digest(verifier), padding: false)
    # prompt=consent がないと、2回目以降の認証でリフレッシュトークンが返らない
    params = { client_id: client.fetch("client_id"), redirect_uri:, response_type: "code", scope: @scope, state:,
               code_challenge: challenge, code_challenge_method: "S256", access_type: "offline", prompt: "consent" }
    "#{client.fetch("auth_uri")}?#{URI.encode_www_form(params)}"
  end

  # ブラウザは favicon なども取りに来るので、認証結果が届くまで受け続ける
  def receive_code(server, state)
    loop do
      socket = server.accept
      query = URI(socket.gets.to_s.split[1] || "/").query
      params = URI.decode_www_form(query.to_s).to_h
      valid = params["state"] == state
      message = valid ? "認証の結果を受け取った。このページは閉じてよい。" : "Not Found"
      socket.write("HTTP/1.1 #{valid ? "200 OK" : "404 Not Found"}\r\nContent-Type: text/plain; charset=utf-8\r\n" \
                   "Content-Length: #{message.bytesize}\r\nConnection: close\r\n\r\n#{message}")
      socket.close
      next unless valid
      raise "認証に失敗した: #{params["error"]}" if params["error"]

      return params.fetch("code")
    end
  end

  def request_token(params)
    response = Net::HTTP.post_form(URI(client.fetch("token_uri")),
                                   params.merge(client_id: client.fetch("client_id"), client_secret: client["client_secret"]))
    body = JSON.parse(response.body)
    raise "トークンを取得できない: #{body["error"]} #{body["error_description"]}" unless response.is_a?(Net::HTTPSuccess)

    body
  end

  def save(refresh_token)
    FileUtils.mkdir_p(File.dirname(@token_path), mode: 0o700)
    File.open(@token_path, File::WRONLY | File::CREAT | File::TRUNC, 0o600) do |file|
      file.write(JSON.generate(refresh_token:))
    end
  end
end
