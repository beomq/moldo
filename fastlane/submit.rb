# review.yaml이 부른다: ruby fastlane/submit.rb ios|android
# 빌드와 업로드는 하지 않는다. 어느 앱인지는 워크플로가 APP_ID로 정한다.
require 'stringio'
require_relative 'review'

# App Store Connect에 묻고 답을 받는다. fastlane의 spaceship을 쓴다.
class AppStoreConnect
  def initialize(app_id, env)
    require 'spaceship'
    @app_id = app_id
    Spaceship::ConnectAPI.token = Spaceship::ConnectAPI::Token.create(
      key_id: env.fetch('ASC_KEY_ID'), issuer_id: env.fetch('ASC_ISSUER_ID'), key: env.fetch('ASC_KEY_P8')
    )
  end

  def app
    @app ||= Spaceship::ConnectAPI::App.find(@app_id)
  end

  def builds(version, build)
    Spaceship::ConnectAPI::Build.all(app_id: app.id, version: version, build_number: build, platform: Review::AppStore::IOS)
  end

  def version(id)
    Spaceship::ConnectAPI::AppStoreVersion.get(app_store_version_id: id)
  end

  def items(list)
    Spaceship::ConnectAPI.get_review_submission_items(review_submission_id: list, includes: 'appStoreVersion')
      .all_pages.flat_map { |page| page.body.fetch('data') }
  end
end

# Play의 "편집" 하나를 열고, 넣지 않으면 버린다.
class PlayConsole
  def initialize(app_id, env)
    require 'google/apis/androidpublisher_v3'
    require 'googleauth'
    @api = Google::Apis::AndroidpublisherV3
    @app_id = app_id
    @play = @api::AndroidPublisherService.new
    @play.authorization = env['PLAY_ACCESS_TOKEN'] || Google::Auth::ServiceAccountCredentials.make_creds(
      json_key_io: StringIO.new(env.fetch('PLAY_SERVICE_ACCOUNT_JSON')), scope: @api::AUTH_ANDROIDPUBLISHER
    )
  end

  def open
    @edit = @play.insert_edit(@app_id).id
  end

  def production
    releases('production')
  end

  def internal
    releases('internal')
  end

  def listings
    @listings ||= @play.list_edit_listings(@app_id, @edit).listings || []
  end

  def images(language, kind)
    (@play.list_edit_images(@app_id, @edit, language, kind).images || []).length
  end

  def contact_email
    @play.get_edit_detail(@app_id, @edit).contact_email
  end

  def release(version, build, notes)
    texts = notes.map { |language, text| @api::LocalizedText.new(language: language, text: text) }
    release = @api::TrackRelease.new(name: version, version_codes: [build], status: 'completed', release_notes: texts)
    @play.update_edit_track(@app_id, @edit, 'production', @api::Track.new(track: 'production', releases: [release]))
  end

  def validate
    @play.validate_edit(@app_id, @edit)
  end

  # 앞서 넣은 심사가 아직 돌고 있으면 그것을 취소하지 않고 멈춘다.
  def commit
    @play.commit_edit(@app_id, @edit, changes_in_review_behavior: 'ERROR_IF_IN_REVIEW')
    @edit = nil
  end

  def close
    @play.delete_edit(@app_id, @edit) if @edit
  rescue Google::Apis::Error => e
    warn "열어 둔 편집을 지우지 못했어요: #{e.class}"
  ensure
    @edit = nil
  end

  private

  def releases(track)
    @play.get_edit_track(@app_id, @edit, track).releases || []
  rescue Google::Apis::ClientError => e
    raise unless e.status_code == 404
    []
  end
end

def submit(platform, env)
  number = { 'ios' => /\A[1-9]\d{0,3}(\.\d{1,2}){0,2}\z/, 'android' => /\A[1-9]\d{0,9}\z/ }[platform]
  Review.stop!('ios나 android 가운데 하나를 골라 주세요') unless number
  asked = {
    version: Review.input(env, 'VERSION', /\A\d+\.\d+\.\d+\z/),
    build: Review.input(env, 'BUILD', number),
    notes: Review.notes(env)
  }
  app_id = env.fetch('APP_ID')
  return Review::AppStore.new(store: AppStoreConnect.new(app_id, env)).submit(**asked) if platform == 'ios'
  Review::Play.new(store: PlayConsole.new(app_id, env)).submit(**asked)
end

if $PROGRAM_NAME == __FILE__
  $stdout.sync = true
  begin
    submit(ARGV.first, ENV)
  rescue StandardError => e
    warn "#{e.class}\n#{(e.backtrace || []).first(8).join("\n")}" unless e.is_a?(Review::Stop)
    puts "::error::#{Review.words(e).gsub('%', '%25')}"
    exit 1
  end
end
