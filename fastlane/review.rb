# 이미 올린 빌드를 심사에 넣는 순서. 스토어에 묻고 답을 받는 것은 submit.rb가 건네준다.
# 다른 버전의 심사는 건드리지 않고, 고칠 것이 있으면 아무것도 바꾸기 전에 말한다.
module Review
  # 무엇이 빠졌는지 한 줄로 말하고 멈춘다.
  class Stop < StandardError; end

  NOTES_MAX = 500

  def self.stop!(words)
    raise Stop, words
  end

  def self.input(env, name, shape)
    value = env.fetch(name, '').strip
    stop!("#{name}을 읽지 못했어요") unless value.match?(shape)
    value
  end

  def self.notes(env)
    { 'ko' => 'NOTES_KO', 'en' => 'NOTES_EN' }.transform_values do |name|
      text = input(env, name, /\S/)
      stop!("달라진 것은 #{NOTES_MAX}자까지 적을 수 있어요") if text.length > NOTES_MAX
      text
    end
  end

  class AppStore
    LIVE = %w[READY_FOR_DISTRIBUTION PROCESSING_FOR_DISTRIBUTION REPLACED_WITH_NEW_VERSION].freeze
    WAITING = %w[WAITING_FOR_REVIEW IN_REVIEW ACCEPTED WAITING_FOR_EXPORT_COMPLIANCE].freeze
    APPROVED = %w[PENDING_DEVELOPER_RELEASE PENDING_APPLE_RELEASE].freeze
    HANDED_IN = (LIVE + WAITING + APPROVED).freeze
    # 심사 목록에 담겼지만 아직 보내지 않았다.
    COLLECTED = 'READY_FOR_REVIEW'.freeze
    IOS = 'IOS'.freeze
    OTHERS = '보내지 않은 심사 목록에 다른 것이 담겨 있어요. App Store Connect에서 비워 주세요'.freeze

    # store: app, builds(version, build), version(id), items(list)
    def initialize(store:, pause: ->(seconds) { sleep(seconds) }, say: ->(line) { puts line })
      @store = store
      @pause = pause
      @say = say
    end

    def submit(version:, build:, notes:)
      @app = @store.app or Review.stop!('App Store Connect에 이 앱이 없어요')
      versions = read_versions
      same = versions.find { |one| one.version_string == version }
      return @say.call("#{version}+#{build}은 이미 심사에 들어갔어요") if handed_in?(same, build)

      other = versions.find { |one| one != same && (WAITING + APPROVED).include?(one.app_version_state) }
      Review.stop!(busy(other)) if other
      is_first = versions.none? { |one| LIVE.include?(one.app_version_state) }
      stop_when_missing(versions) if is_first
      ready = wait_for_build(version, build)
      Review.stop!('App Store Connect에서 이 빌드의 암호화 사용 여부를 먼저 답해 주세요') if ready.uses_non_exempt_encryption.nil?

      edited = same if same&.app_version_state == COLLECTED
      edited ||= prepare(version, ready, is_first ? nil : notes)
      hand_in(edited, build)
      @say.call("#{version}+#{build}을 App Store 심사에 넣었어요. 승인돼도 스스로 공개되지 않아요")
    end

    private

    def read_versions
      @app.get_app_store_versions(filter: { platform: IOS })
    end

    def handed_in?(version, build)
      return false unless version && HANDED_IN.include?(version.app_version_state)
      there = build_of(version)
      return true if there == build
      Review.stop!("#{version.version_string}은 다른 빌드(#{there || '모름'})로 이미 심사에 들어갔어요. 버전을 올려서 다시 올려 주세요")
    end

    def build_of(version)
      if_any { version.get_build }&.version
    end

    # 스토어에 아직 없는 것을 물으면 fastlane은 빈 값이 아니라 오류로 답한다.
    def if_any
      yield
    rescue StandardError => e
      raise unless e.message.match?(/\ANo data\z|There is no resource of type/)
      nil
    end

    def busy(version)
      name = version.version_string
      return "#{name}이 승인돼서 공개를 기다리고 있어요. 그 버전을 먼저 공개하거나 취소해 주세요" if APPROVED.include?(version.app_version_state)
      "#{name}이 심사 중이에요. 끝난 뒤에 넣거나 App Store Connect에서 그 심사를 먼저 취소해 주세요"
    end

    # 방금 올린 빌드는 Apple이 처리하는 동안 심사에 넣을 수 없다.
    def wait_for_build(version, build)
      60.times do |turn|
        @pause.call(45) if turn.positive?
        found = @store.builds(version, build).first
        next unless found
        return found if found.processing_state == 'VALID' && !found.expired
        Review.stop!("#{version}+#{build} 빌드를 쓸 수 없어요 (#{found.expired ? '기간 지남' : found.processing_state})") unless found.processing_state == 'PROCESSING'
      end
      Review.stop!("#{version}+#{build} 빌드가 TestFlight에 없거나 아직 처리 중이에요")
    end

    # 첫 출시에는 스토어 페이지가 비어 있을 수 있다. API 키로 볼 수 있는 것만 본다.
    # 연령 등급과 앱이 모으는 정보는 Apple의 답으로 안다.
    def stop_when_missing(versions)
      page = versions.find { |one| editable?(one) || one.app_version_state == COLLECTED }
      missing = page ? on_the_page(page) : ['버전 페이지']
      missing += about_the_app
      Review.stop!("App Store Connect에서 먼저 채워 주세요: #{missing.join(', ')}") if missing.any?
    end

    def on_the_page(version)
      texts = version.get_app_store_version_localizations
      missing = texts.empty? ? ['스토어 글'] : []
      texts.each do |text|
        lacks = []
        lacks << '설명' if blank?(text.description)
        lacks << '키워드' if blank?(text.keywords)
        lacks << '지원 URL' if blank?(text.support_url)
        lacks << '스크린샷' if text.get_app_screenshot_sets.all? { |set| (set.app_screenshots || []).empty? }
        missing << "#{text.locale} #{lacks.join('·')}" if lacks.any?
      end
      missing << '저작권' if blank?(version.copyright)
      contact = if_any { version.fetch_app_store_review_detail }
      known = contact && [contact.contact_first_name, contact.contact_last_name, contact.contact_phone, contact.contact_email]
      missing << '심사 연락처' if known.nil? || known.any? { |one| blank?(one) }
      missing
    end

    def about_the_app
      missing = []
      info = @app.fetch_edit_app_info
      missing << '카테고리' unless info&.primary_category
      links = info ? info.get_app_info_localizations : []
      missing << '개인정보 처리방침 URL' if links.empty? || links.any? { |one| blank?(one.privacy_policy_url) }
      missing << '콘텐츠 권리' if blank?(@app.content_rights_declaration)
      missing << '가격' unless if_any { @app.fetch_app_price_schedule }
      missing
    end

    def blank?(value)
      value.to_s.strip.empty?
    end

    def editable?(version)
      !(HANDED_IN + [COLLECTED]).include?(version.app_version_state)
    end

    def prepare(version, build, notes)
      # 심사 중인 것이 없음을 위에서 보았으므로, 고치는 것은 아직 넣지 않은 버전뿐이다.
      @app.ensure_version!(version, platform: IOS)
      page = read_versions.find { |one| one.version_string == version && editable?(one) }
      Review.stop!("#{version} 버전을 App Store Connect에 만들지 못했어요") unless page
      page.update(attributes: { releaseType: 'MANUAL' })
      # 첫 버전에는 달라진 것을 적을 수 없다. 스토어에 없는 언어는 만들지 않는다.
      if notes
        page.get_app_store_version_localizations.each do |text|
          text.update(attributes: { whatsNew: notes[text.locale.split('-').first] || notes.fetch('en') })
        end
      end
      page.select_build(build_id: build.id)
      page
    end

    def hand_in(page, build)
      check_manual(page, build)
      running = @app.get_in_progress_review_submissions(platform: IOS)
      Review.stop!('다른 심사가 진행 중이에요. App Store Connect에서 확인해 주세요') unless running.all?(&:items_only?)
      list = collect(page)
      # 담는 동안 바뀌지 않았는지 보내기 바로 전에 한 번 더 본다.
      check_manual(page, build)
      Review.stop!(OTHERS) unless versions_in(list) == [page.id]
      list.submit_for_review
      Review.stop!('보냈지만 심사 대기로 바뀐 것을 확인하지 못했어요. App Store Connect에서 확인해 주세요') unless reaches?(page, WAITING)
    end

    def check_manual(page, build)
      now = @store.version(page.id)
      Review.stop!("#{page.version_string}이 직접 공개로 되어 있지 않아서 심사에 넣지 않았어요") unless now.release_type == 'MANUAL'
      Review.stop!("#{page.version_string}에 다른 빌드가 골라져 있어서 심사에 넣지 않았어요") unless build_of(now) == build
    end

    # 이 버전 하나만 담겨 있을 때만 보낸다. 적다 만 앱 내 구입이 함께 나가지 않게 한다.
    def collect(page)
      list = @app.get_ready_review_submission(platform: IOS)
      inside = list ? versions_in(list) : []
      return list if inside == [page.id] && page.app_version_state == COLLECTED
      Review.stop!(OTHERS) unless inside.empty?
      list ||= @app.create_review_submission(platform: IOS)
      list.add_app_store_version_to_review_items(app_store_version_id: page.id)
      Review.stop!('심사 목록에 담았지만 준비되지 않았어요. App Store Connect에서 확인해 주세요') unless reaches?(page, [COLLECTED])
      list
    end

    # 목록에 담긴 것마다 어느 버전인지, 버전이 아니면 nil. 뺀 것도 REMOVED로 남아 있어서 세지 않는다.
    def versions_in(list)
      @store.items(list.id)
        .reject { |item| item.dig('attributes', 'state') == 'REMOVED' }
        .map { |item| item.dig('relationships', 'appStoreVersion', 'data', 'id') }
    end

    def reaches?(page, states)
      10.times.any? do |turn|
        @pause.call(15) if turn.positive?
        states.include?(@store.version(page.id).app_version_state)
      end
    end
  end

  class Play
    # store: open, production, internal, listings, images(language, kind), contact_email,
    #        release(version, build, notes), validate, commit, close
    LANGUAGES = { 'ko-KR' => 'ko' }.freeze
    IMAGES = { 'phoneScreenshots' => ['휴대전화 스크린샷', 2], 'icon' => ['아이콘', 1], 'featureGraphic' => ['대표 이미지', 1] }.freeze

    def initialize(store:, say: ->(line) { puts line })
      @store = store
      @say = say
    end

    def submit(version:, build:, notes:)
      @store.open
      return @say.call("#{version}+#{build}은 이미 Play 심사에 들어갔어요") if look(version, build)
      texts = notes_for_the_store(notes)
      @store.release(version, build, texts)
      # 받아 주지 않을 이유가 있으면 넣기 전에 여기서 안다.
      @store.validate
      @store.commit
      @say.call("#{version}+#{build}을 Play 심사에 넣었어요")
    ensure
      @store.close
    end

    private

    # 이미 들어갔으면 true.
    def look(version, build)
      production = @store.production
      mine = production.find { |release| codes(release).include?(build) }
      return true if mine && %w[completed inProgress].include?(mine.status)
      # 단계적으로 내는 중이거나 멈춘 출시, 적다 만 출시를 새 버전이 덮어쓰지 않게 한다.
      unfinished = production.find { |release| release.status != 'completed' }
      Review.stop!("Play 프로덕션에 끝나지 않은 출시가 있어요 (#{unfinished.status}). Play Console에서 먼저 끝내 주세요") if unfinished
      Review.stop!("#{version}+#{build} 빌드가 Play 내부 테스트에 없어요") unless @store.internal.any? { |release| codes(release).include?(build) }
      stop_when_missing if production.empty?
      false
    end

    def codes(release)
      (release.version_codes || []).map(&:to_s)
    end

    # 첫 출시에는 스토어 페이지가 비어 있을 수 있다. API로 볼 수 있는 것만 본다.
    def stop_when_missing
      missing = @store.listings.empty? ? ['스토어 글'] : []
      @store.listings.each do |listing|
        lacks = []
        lacks << '앱 이름' if blank?(listing.title)
        lacks << '짧은 설명' if blank?(listing.short_description)
        lacks << '자세한 설명' if blank?(listing.full_description)
        IMAGES.each { |kind, (name, least)| lacks << name if @store.images(listing.language, kind) < least }
        missing << "#{listing.language} #{lacks.join('·')}" if lacks.any?
      end
      missing << '연락처 이메일' if blank?(@store.contact_email)
      Review.stop!("Play Console에서 먼저 채워 주세요: #{missing.join(', ')}") if missing.any?
    end

    def blank?(value)
      value.to_s.strip.empty?
    end

    # 스토어 글이 있는 언어에만 적을 수 있다.
    def notes_for_the_store(notes)
      languages = @store.listings.map(&:language)
      texts = languages.each_with_object({}) do |language, all|
        kind = language.split('-').first
        all[language] = notes[kind] if notes.key?(kind)
      end
      Review.stop!('Play에 한국어나 영어 스토어 글이 없어요') if texts.empty?
      texts
    end
  end

  # Apple만 볼 수 있어서 넣어 보아야 아는 것.
  UNSEEN = { /App Privacy|Data ?Usages/i => '앱이 모으는 정보(개인정보 보호)', /age ?rating/i => '연령 등급' }.freeze

  # 스토어가 거절한 말을 한 줄로 옮긴다. 아는 것은 할 일로 바꾼다.
  def self.words(error)
    said = error.message.to_s.gsub(/\s+/, ' ').strip
    return said if error.is_a?(Stop)
    return '아직 공개한 적이 없는 앱은 Play Console에서 앱 설정을 마치고 첫 출시를 한 번 직접 해야 해요. 그다음부터 여기서 넣을 수 있어요' if said.match?(/draft app/i)
    return '다른 변경이 이미 Play 심사 중이에요. 그 심사가 끝난 뒤에 다시 넣어 주세요' if said.match?(/in ?review/i) && error.class.name.start_with?('Google')
    lacks = UNSEEN.select { |shape,| said.match?(shape) }.values
    return "App Store Connect에서 먼저 채워 주세요: #{lacks.join(', ')} (#{said[0, 500]})" if lacks.any?
    "스토어가 받지 않았어요: #{said[0, 700]}"
  end
end
