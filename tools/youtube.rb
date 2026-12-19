# ../rand-shorts の認証と投稿の処理を、この repo 用の設定で使う。
ROOT = File.expand_path("..", __dir__)
# ロケールが C でも日本語のファイルを読めるようにする。
Encoding.default_external = Encoding::UTF_8
require "json"
require "net/http"
require "time"
require_relative "../../rand-shorts/lib/google_auth"
require_relative "../../rand-shorts/lib/youtube"

# 再生リストを編集するには、投稿より広い管理の権限が要る。
SCOPE = "https://www.googleapis.com/auth/youtube".freeze
PLAYLIST = "factorio".freeze

def google_auth = GoogleAuth.new(dir: "#{ROOT}/secrets/youtube", scope: SCOPE)

def api(token, method, path, body = nil)
  uri = URI("https://www.googleapis.com/youtube/v3/#{path}")
  request = Net::HTTP.const_get(method).new(uri, "Authorization" => "Bearer #{token}",
                                                 "Content-Type" => "application/json; charset=UTF-8")
  request.body = JSON.generate(body) if body
  response = Net::HTTP.start(uri.host, uri.port, use_ssl: true) { |http| http.request(request) }
  raise "YouTube がエラーを返した: #{response.code} #{response.body}" unless response.is_a?(Net::HTTPSuccess)

  JSON.parse(response.body)
end

def playlist_id(token, title)
  page = nil
  loop do
    query = URI.encode_www_form({ part: "snippet", mine: true, maxResults: 50, pageToken: page }.compact)
    list = api(token, "Get", "playlists?#{query}")
    found = list["items"].find { |p| p.dig("snippet", "title") == title }
    return found["id"] if found
    page = list["nextPageToken"] or raise "再生リスト「#{title}」がない。YouTube Studio で作ること"
  end
end

def add_to_playlist(token, video_id)
  id = playlist_id(token, PLAYLIST)
  api(token, "Post", "playlistItems?part=snippet",
      { snippet: { playlistId: id, resourceId: { kind: "youtube#video", videoId: video_id } } })
end

def playlist_url(token) = "https://www.youtube.com/playlist?list=#{playlist_id(token, PLAYLIST)}"

# description.md から、タイトルと YouTube の説明欄の文を作る。説明欄には再生リストへのリンクを入れる。
def title_and_description(path, token)
  text = File.read(path, encoding: "UTF-8")
  title = text[/^# タイトル\n+(.+)$/, 1].strip
  # YouTube の説明欄は < と > を受け付けない
  body = text.split("# 概要欄", 2)[1].strip.gsub(/^#+ /, "■").tr("<>", "＜＞")
  intro, rest = body.split("\n\n■", 2)
  [title, "#{intro}\n\nシリーズの再生リスト: #{playlist_url(token)}\n\n■#{rest}"]
end

def update_description(token, video_id, description)
  snippet = api(token, "Get", "videos?part=snippet&id=#{video_id}")["items"].first["snippet"]
  api(token, "Put", "videos?part=snippet",
      { id: video_id, snippet: snippet.slice("title", "categoryId", "tags", "defaultLanguage").merge("description" => description) })
end

# status は PUT で丸ごと置き換わるので、今の値に公開範囲だけ重ねて送る。
def set_privacy(token, video_id, privacy)
  status = api(token, "Get", "videos?part=status&id=#{video_id}")["items"].first["status"]
  keep = status.slice("embeddable", "license", "publicStatsViewable", "selfDeclaredMadeForKids", "containsSyntheticMedia")
  api(token, "Put", "videos?part=status", { id: video_id, status: keep.merge("privacyStatus" => privacy) })
end

# 動画を消し、再生リストに残る「利用できない動画」の項目も外す。
def delete_video(token, video_id)
  pid = playlist_id(token, PLAYLIST)
  items = api(token, "Get", "playlistItems?part=snippet&maxResults=50&playlistId=#{pid}&videoId=#{video_id}")["items"]
  items.each { |i| raw_delete(token, "playlistItems?id=#{i["id"]}") }
  raw_delete(token, "videos?id=#{video_id}")
end

def raw_delete(token, path)
  uri = URI("https://www.googleapis.com/youtube/v3/#{path}")
  response = Net::HTTP.start(uri.host, uri.port, use_ssl: true) do |http|
    http.request(Net::HTTP::Delete.new(uri, "Authorization" => "Bearer #{token}"))
  end
  raise "YouTube がエラーを返した: #{response.code} #{response.body}" unless response.is_a?(Net::HTTPSuccess)
end

