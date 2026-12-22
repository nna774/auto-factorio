require "json"
require "net/http"

class YoutubeUploader
  BASE_URL = "https://www.googleapis.com".freeze
  GAMING = "20".freeze

  def initialize(access_token, base_url: BASE_URL)
    @access_token = access_token
    @base_url = base_url
  end

  # 動画を送る直前に yield する。それより前の失敗では YouTube に何も残らない。
  def upload(path, title:, description:, privacy:, category: GAMING)
    session = start_session(path, title:, description:, privacy:, category:)
    yield
    request = Net::HTTP::Put.new(session, "Content-Type" => "video/mp4")
    request.body = File.binread(path)
    JSON.parse(send_request(session, request).body).fetch("id")
  end

  def set_thumbnail(video_id, path)
    uri = URI("#{@base_url}/upload/youtube/v3/thumbnails/set?#{URI.encode_www_form(uploadType: "media", videoId: video_id)}")
    request = Net::HTTP::Post.new(uri, "Content-Type" => "image/png")
    request.body = File.binread(path)
    send_request(uri, request)
  end

  private

  def start_session(path, title:, description:, privacy:, category:)
    uri = URI("#{@base_url}/upload/youtube/v3/videos?uploadType=resumable&part=snippet,status")
    request = Net::HTTP::Post.new(uri, "Content-Type" => "application/json; charset=UTF-8",
                                       "X-Upload-Content-Length" => File.size(path).to_s,
                                       "X-Upload-Content-Type" => "video/mp4")
    request.body = JSON.generate(
      snippet: { title:, description:, categoryId: category, defaultLanguage: "ja", defaultAudioLanguage: "ja" },
      status: { privacyStatus: privacy, selfDeclaredMadeForKids: false }
    )
    URI(send_request(uri, request).fetch("Location"))
  end

  def send_request(uri, request)
    request["Authorization"] = "Bearer #{@access_token}"
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", read_timeout: 300) do |http|
      http.request(request)
    end
    raise "YouTube がエラーを返した: #{response.code} #{response.body}" unless response.is_a?(Net::HTTPSuccess)

    response
  end
end
