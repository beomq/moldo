# 스토어 대신 정해 둔 답을 하는 것으로 순서를 확인한다: ruby fastlane/review_test.rb
require 'minitest/autorun'
require 'yaml'
require_relative 'review'

NOTES = { 'ko' => '고쳤어요', 'en' => 'Fixed' }.freeze

module Log
  attr_accessor :log

  def did(*what)
    log << what
  end
end

class ReviewTest < Minitest::Test
  # App Store Connect처럼 답하는 앱 하나.
  class FakeApple
    include Log
    Build = Struct.new(:id, :version, :processing_state, :expired, :uses_non_exempt_encryption, keyword_init: true)
    Text = Struct.new(:owner, :locale, :description, :keywords, :support_url, :shots, keyword_init: true) do
      def update(attributes:) = owner.did(:notes, locale, attributes.fetch(:whatsNew))
      def get_app_screenshot_sets = [Struct.new(:app_screenshots).new(shots)]
    end
    Contact = Struct.new(:contact_first_name, :contact_last_name, :contact_phone, :contact_email)
    Info = Struct.new(:primary_category, :links) do
      def get_app_info_localizations = links.map { |url| Struct.new(:privacy_policy_url).new(url) }
    end
    Version = Struct.new(:owner, :id, :version_string, :app_version_state, :release_type, :copyright, :build, :texts, :contact, keyword_init: true) do
      # Apple에 없는 것을 물으면 fastlane은 이렇게 답한다.
      def get_build = build || raise('No data')
      def get_app_store_version_localizations = texts
      def fetch_app_store_review_detail = contact || raise('No data')

      def update(attributes:)
        owner.did(:update, version_string, attributes)
        self.release_type = attributes[:releaseType] unless owner.keeps_automatic
      end

      def select_build(build_id:)
        owner.did(:select, version_string, build_id)
        self.build = owner.builds_there.find { |one| one.id == build_id }
      end
    end
    # Apple이 주는 모양 그대로다. 목록에서 뺀 것도 REMOVED로 남는다.
    def self.item(version, state: 'READY_FOR_REVIEW')
      linked = version && { 'type' => 'appStoreVersions', 'id' => version }
      { 'attributes' => { 'state' => state }, 'relationships' => { 'appStoreVersion' => { 'data' => linked } } }
    end

    List = Struct.new(:owner, :items, :others) do
      def id = 'list'

      def add_app_store_version_to_review_items(app_store_version_id:)
        owner.did(:collect, app_store_version_id)
        items << FakeApple.item(app_store_version_id)
        owner.late&.call(items)
        owner.version(app_store_version_id).app_version_state = 'READY_FOR_REVIEW' unless owner.stays == :uncollected
      end

      def items_only? = others

      def submit_for_review
        owner.did(:send)
        return if owner.stays == :unsent
        owner.versions.each { |one| one.app_version_state = 'WAITING_FOR_REVIEW' if one.app_version_state == 'READY_FOR_REVIEW' }
      end
    end

    attr_accessor :versions, :builds_there, :keeps_automatic, :stays, :running, :list, :late, :info, :price, :content_rights_declaration

    def initialize
      @log = []
      @builds_there = [Build.new(id: 'b18', version: '18', processing_state: 'VALID', expired: false, uses_non_exempt_encryption: false)]
      @versions = [page('v1', '1.0.5', 'READY_FOR_DISTRIBUTION')]
      @running = []
      @info = Info.new('TRAVEL', ['https://example.invalid/privacy'])
      @price = :free
      @content_rights_declaration = 'DOES_NOT_USE_THIRD_PARTY_CONTENT'
    end

    def page(id, name, state, build: nil, locales: %w[ko en-US], release_type: 'AFTER_APPROVAL')
      texts = locales.map { |locale| Text.new(owner: self, locale: locale, description: '글', keywords: '여행', support_url: 'https://example.invalid', shots: [1]) }
      Version.new(owner: self, id: id, version_string: name, app_version_state: state, release_type: release_type,
        copyright: '2026', build: build, texts: texts, contact: Contact.new('a', 'b', 'c', 'd'))
    end

    def app = self
    def builds(_version, build) = builds_there.select { |one| one.version == build }
    def version(id) = versions.find { |one| one.id == id }
    def get_app_store_versions(filter:) = filter.fetch(:platform) == 'IOS' ? versions : []
    def fetch_edit_app_info = info
    def fetch_app_price_schedule = price
    def get_in_progress_review_submissions(platform:) = platform && running
    def get_ready_review_submission(platform:, **) = platform && list
    def items(id) = id == 'list' ? list.items : raise('another list')

    def create_review_submission(platform:)
      did(:list, platform)
      self.list = List.new(self, [], false)
    end

    def ensure_version!(name, platform:)
      did(:version, name, platform)
      open = versions.find { |one| one.app_version_state == 'PREPARE_FOR_SUBMISSION' }
      open ? open.version_string = name : versions << page('v2', name, 'PREPARE_FOR_SUBMISSION')
    end
  end

  def setup
    @apple = FakeApple.new
    @said = []
    @waits = []
  end

  def apple(version: '1.0.6', build: '18')
    Review::AppStore.new(store: @apple, pause: ->(seconds) { @waits << seconds }, say: ->(line) { @said << line })
      .submit(version: version, build: build, notes: NOTES)
  end

  def stopped
    error = assert_raises(Review::Stop) { yield }
    error.message
  end

  def changed_nothing
    assert_empty @apple.log
  end

  def test_an_update_goes_in_by_this_order
    apple
    assert_equal [
      [:version, '1.0.6', 'IOS'],
      [:update, '1.0.6', { releaseType: 'MANUAL' }],
      [:notes, 'ko', '고쳤어요'], [:notes, 'en-US', 'Fixed'],
      [:select, '1.0.6', 'b18'],
      [:list, 'IOS'], [:collect, 'v2'], [:send]
    ], @apple.log
    assert_match(/심사에 넣었어요/, @said.last)
  end

  def test_no_language_is_made_that_the_store_does_not_have
    @apple.versions << @apple.page('v2', '1.0.6', 'PREPARE_FOR_SUBMISSION', locales: %w[ko])
    apple
    assert_equal [[:notes, 'ko', '고쳤어요']], @apple.log.select { |what,| what == :notes }
  end

  def test_the_same_build_twice_is_no_failure_and_sends_nothing
    %w[WAITING_FOR_REVIEW IN_REVIEW PENDING_DEVELOPER_RELEASE READY_FOR_DISTRIBUTION].each do |state|
      @apple.versions = [@apple.page('v2', '1.0.6', state, build: @apple.builds_there.first)]
      apple
      assert_match(/이미 심사에 들어갔어요/, @said.last)
    end
    changed_nothing
  end

  def test_a_version_without_its_build_is_not_sent
    @apple.versions = [@apple.page('v2', '1.0.6', 'WAITING_FOR_REVIEW')]
    assert_match(/다른 빌드\(모름\)/, stopped { apple })
    @apple.versions = [@apple.page('v1', '1.0.5', 'READY_FOR_DISTRIBUTION'), @apple.page('v2', '1.0.6', 'READY_FOR_REVIEW', release_type: 'MANUAL')]
    assert_match(/다른 빌드가 골라져/, stopped { apple })
    changed_nothing
  end

  def test_a_version_with_another_build_in_review_stays
    @apple.versions = [@apple.page('v2', '1.0.6', 'WAITING_FOR_REVIEW', build: FakeApple::Build.new(version: '17'))]
    assert_match(/다른 빌드\(17\)/, stopped { apple })
    changed_nothing
  end

  def test_the_review_of_another_version_is_never_touched
    { 'WAITING_FOR_REVIEW' => /심사 중/, 'IN_REVIEW' => /심사 중/, 'PENDING_DEVELOPER_RELEASE' => /공개를 기다리고/ }.each do |state, words|
      @apple.versions << @apple.page('v9', '1.0.7', state)
      assert_match(words, stopped { apple })
      @apple.versions.pop
    end
    changed_nothing
  end

  def test_it_waits_for_apple_and_says_when_the_build_never_comes
    ready = @apple.builds_there.first
    ready.processing_state = 'PROCESSING'
    assert_match(/없거나 아직 처리 중/, stopped { apple })
    assert_equal 59, @waits.length
    ready.processing_state = 'INVALID'
    assert_match(/INVALID/, stopped { apple })
    ready.processing_state = 'VALID'
    ready.expired = true
    assert_match(/기간 지남/, stopped { apple })
    @apple.builds_there = []
    assert_match(/TestFlight에 없거나/, stopped { apple })
    changed_nothing
  end

  def test_nothing_is_sent_when_the_version_would_publish_itself
    @apple.keeps_automatic = true
    assert_match(/직접 공개로 되어 있지 않아서/, stopped { apple })
    refute_includes @apple.log, [:send]
    refute(@apple.log.any? { |what,| what == :collect })
  end

  def test_a_run_that_broke_off_before_sending_is_finished
    @apple.versions << @apple.page('v2', '1.0.6', 'READY_FOR_REVIEW', build: @apple.builds_there.first, release_type: 'MANUAL')
    @apple.list = FakeApple::List.new(@apple, [FakeApple.item('v2')], false)
    apple
    assert_equal [[:send]], @apple.log
  end

  def test_nothing_is_sent_beside_another_submission
    @apple.running = [FakeApple::List.new(@apple, [FakeApple.item('v2')], false)]
    assert_match(/다른 심사가 진행 중/, stopped { apple })
    refute(@apple.log.any? { |what,| %i[list collect send].include?(what) })
    @apple.versions.pop
    @apple.running = [FakeApple::List.new(@apple, [FakeApple.item(nil)], true)]
    apple
    assert_equal [:send], @apple.log.last
  end

  def test_it_says_done_only_when_apple_says_so
    @apple.stays = :uncollected
    assert_match(/준비되지 않았어요/, stopped { apple })
    refute_includes @apple.log, [:send]
    setup
    @apple.stays = :unsent
    assert_match(/확인하지 못했어요/, stopped { apple })
    assert_empty @said
  end

  def test_what_was_taken_out_of_the_list_does_not_count
    @apple.versions << @apple.page('v2', '1.0.6', 'READY_FOR_REVIEW', build: @apple.builds_there.first, release_type: 'MANUAL')
    gone = [FakeApple.item(nil, state: 'REMOVED'), FakeApple.item('v1', state: 'REMOVED')]
    @apple.list = FakeApple::List.new(@apple, [FakeApple.item('v2'), *gone], false)
    apple
    assert_equal [[:send]], @apple.log
    setup
    @apple.list = FakeApple::List.new(@apple, gone, false)
    apple
    assert_equal [[:collect, 'v2'], [:send]], @apple.log.last(2)
  end

  def test_what_is_put_in_while_it_waits_does_not_go_along
    beside = ->(items) { items << FakeApple.item(nil) }
    instead = ->(items) { items.replace([FakeApple.item('v9')]) }
    [beside, instead].each do |change|
      setup
      @apple.late = change
      assert_match(/다른 것이 담겨/, stopped { apple })
      refute_includes @apple.log, [:send]
    end
  end

  def test_another_version_alone_in_the_list_is_not_sent
    @apple.versions << @apple.page('v2', '1.0.6', 'READY_FOR_REVIEW', build: @apple.builds_there.first, release_type: 'MANUAL')
    @apple.list = FakeApple::List.new(@apple, [FakeApple.item('v9')], false)
    assert_match(/다른 것이 담겨/, stopped { apple })
    changed_nothing
  end

  def test_what_lies_beside_the_version_in_an_unsent_list_does_not_go_along
    @apple.versions << @apple.page('v2', '1.0.6', 'READY_FOR_REVIEW', build: @apple.builds_there.first, release_type: 'MANUAL')
    @apple.list = FakeApple::List.new(@apple, [FakeApple.item('v2'), FakeApple.item(nil)], false)
    assert_match(/다른 것이 담겨/, stopped { apple })
    changed_nothing
  end

  def test_a_list_with_something_unknown_in_it_is_not_sent
    @apple.list = FakeApple::List.new(@apple, [FakeApple.item(nil)], true)
    assert_match(/다른 것이 담겨/, stopped { apple })
    refute_includes @apple.log, [:send]
  end

  def test_a_first_release_names_what_is_missing_before_anything_is_changed
    empty = @apple.page('v1', '1.0', 'PREPARE_FOR_SUBMISSION', locales: %w[ko])
    empty.texts.first.description = ''
    empty.texts.first.shots = []
    empty.copyright = nil
    empty.contact = nil
    @apple.versions = [empty]
    @apple.info = FakeApple::Info.new(nil, [''])
    @apple.price = nil
    @apple.content_rights_declaration = nil
    @apple.builds_there = []
    assert_equal 'App Store Connect에서 먼저 채워 주세요: ko 설명·스크린샷, 저작권, 심사 연락처, 카테고리, 개인정보 처리방침 URL, 콘텐츠 권리, 가격',
      stopped { apple(version: '0.1.0') }
    assert_empty @waits
    changed_nothing
  end

  def test_a_complete_first_release_goes_in_without_notes
    @apple.versions = [@apple.page('v1', '1.0', 'PREPARE_FOR_SUBMISSION')]
    apple(version: '0.1.0')
    refute(@apple.log.any? { |what,| what == :notes })
    assert_equal [:send], @apple.log.last
  end

  def test_the_question_of_encryption_is_not_answered_for_him
    @apple.builds_there.first.uses_non_exempt_encryption = nil
    assert_match(/암호화/, stopped { apple })
    changed_nothing
  end

  def test_the_workflow_keeps_its_promises
    file = File.expand_path('../.github/workflows/review.yaml', __dir__)
    workflow = YAML.load_file(file)
    # YAML은 on을 참으로 읽는다. 풀 리퀘스트나 푸시로는 시작하지 않는다.
    assert_equal ['workflow_dispatch'], workflow.fetch(true).keys
    refute_match(/\.dev\z/, workflow.fetch('env').fetch('APP_ID'))
    refute_empty workflow.fetch('jobs')
    assert_empty workflow.fetch('jobs').keys - %w[ios android]
    if workflow.fetch('jobs').key?('android')
      # Play는 앱마다 편집을 하나만 살려 둔다. 업로드와 겹치면 한쪽이 실패하므로 그 줄에 선다.
      others = Dir[File.join(File.dirname(file), '*.y*ml')] - [file]
      groups = others.map { |one| YAML.load_file(one).dig('concurrency', 'group') }
      assert_includes groups, workflow.dig('concurrency', 'group')[/inputs\.platform == 'android' && '([^']+)'/, 1]
    end
    assert_equal false, workflow.dig('concurrency', 'cancel-in-progress')
    workflow.fetch('jobs').each do |platform, job|
      steps = job.fetch('steps')
      assert_equal "github.ref != 'refs/heads/main'", steps.first.fetch('if')
      assert_equal "bundle exec ruby fastlane/submit.rb #{platform}", steps.last.fetch('run')
      steps[0...-1].each { |step| refute_match(/secrets\.|access_token \}\}/, step.to_s) }
      steps.filter_map { |step| step['uses'] }.each { |action| assert_match(/@\h{40}\z/, action) }
      refute_match(/bundler-cache/, job.to_s)
    end
  end

  # Play Console처럼 답하는 앱 하나.
  class FakePlay
    include Log
    Release = Struct.new(:status, :version_codes)
    Listing = Struct.new(:language, :title, :short_description, :full_description)
    attr_accessor :production, :internal, :listings, :shots, :contact_email, :refuses

    def initialize
      @log = []
      @production = [Release.new('completed', [15])]
      @internal = [Release.new('completed', [18])]
      @listings = [Listing.new('ko-KR', '앱', '짧게', '길게')]
      @shots = 4
      @contact_email = 'a@example.invalid'
    end

    def images(_language, _kind) = shots
    def open = did(:open)
    def release(*what) = did(:release, *what)
    def commit = did(:commit)
    def close = did(:close)

    def validate
      did(:validate)
      raise refuses if refuses
    end
  end

  def play(shop, version: '1.0.6', build: '18')
    Review::Play.new(store: shop, say: ->(line) { @said << line }).submit(version: version, build: build, notes: NOTES)
  end

  def test_play_goes_in_by_this_order_and_only_in_languages_it_has
    shop = FakePlay.new
    play(shop)
    assert_equal [[:open], [:release, '1.0.6', '18', { 'ko-KR' => '고쳤어요' }], [:validate], [:commit], [:close]], shop.log
    shop = FakePlay.new
    shop.listings << FakePlay::Listing.new('en-US', 'App', 'short', 'long') << FakePlay::Listing.new('ja-JP', 'a', 'b', 'c')
    play(shop)
    assert_equal({ 'ko-KR' => '고쳤어요', 'en-US' => 'Fixed' }, shop.log[1].last)
  end

  def test_play_sends_the_same_build_only_once
    %w[completed inProgress].each do |status|
      shop = FakePlay.new
      shop.production = [FakePlay::Release.new(status, ['18'])]
      play(shop)
      assert_match(/이미 Play 심사에/, @said.last)
      assert_equal [[:open], [:close]], shop.log
    end
  end

  def test_play_leaves_what_is_unfinished_in_production
    %w[draft inProgress halted].each do |status|
      shop = FakePlay.new
      shop.production << FakePlay::Release.new(status, [16])
      assert_match(/끝나지 않은 출시.*#{status}/, stopped { play(shop) })
      assert_equal [[:open], [:close]], shop.log
    end
  end

  def test_play_needs_the_build_in_internal_testing
    shop = FakePlay.new
    shop.internal = [FakePlay::Release.new('completed', [17]), FakePlay::Release.new('draft', nil)]
    assert_match(/내부 테스트에 없어요/, stopped { play(shop) })
    assert_equal [[:open], [:close]], shop.log
  end

  def test_a_first_release_on_play_names_what_is_missing
    shop = FakePlay.new
    shop.production = []
    shop.listings = [FakePlay::Listing.new('ko-KR', '앱', '', nil)]
    shop.shots = 1
    shop.contact_email = ''
    assert_equal 'Play Console에서 먼저 채워 주세요: ko-KR 짧은 설명·자세한 설명·휴대전화 스크린샷, 연락처 이메일', stopped { play(shop) }
    shop.listings = []
    assert_match(/스토어 글/, stopped { play(shop) })
    refute(shop.log.any? { |what,| what == :release })
  end

  def test_play_commits_nothing_that_it_refuses
    shop = FakePlay.new
    shop.refuses = 'badRequest: Only releases with status draft may be created on draft app.'
    error = assert_raises(RuntimeError) { play(shop) }
    assert_equal [:close], shop.log.last
    refute_includes shop.log, [:commit]
    assert_match(/첫 출시를 한 번 직접/, Review.words(error))
  end

  def test_what_is_asked_for_is_checked
    ask = { 'VERSION' => '1.0.6', 'NOTES_KO' => ' 고침 ', 'NOTES_EN' => 'x' * 500 }
    assert_equal '고침', Review.notes(ask).fetch('ko')
    assert_match(/500자/, stopped { Review.notes(ask.merge('NOTES_EN' => 'x' * 501)) })
    assert_match(/NOTES_KO/, stopped { Review.notes(ask.merge('NOTES_KO' => " \n")) })
    ['1.0', '1.0.6; rm', "1.0.6\nx", ''].each do |bad|
      assert_match(/VERSION/, stopped { Review.input({ 'VERSION' => bad }, 'VERSION', /\A\d+\.\d+\.\d+\z/) })
    end
  end

  def test_what_a_store_says_becomes_one_line
    assert_equal '스토어가 받지 않았어요: a b', Review.words(RuntimeError.new("a\n  b"))
    assert_operator Review.words(RuntimeError.new('x' * 5000)).length, :<, 800
  end

  def test_what_apple_alone_can_see_is_named_in_korean
    said = 'This resource cannot be reviewed. App Data Usages required - You must provide App Privacy answers. ageRatingDeclaration is missing'
    assert_match(/\AApp Store Connect에서 먼저 채워 주세요: 앱이 모으는 정보\(개인정보 보호\), 연령 등급 \(/, Review.words(RuntimeError.new(said)))
  end

  def test_a_store_that_has_no_price_yet_may_say_so_as_an_error
    @apple.versions = [@apple.page('v1', '1.0', 'PREPARE_FOR_SUBMISSION')]
    def @apple.fetch_app_price_schedule = raise('There is no resource of type appPriceSchedules')
    assert_match(/채워 주세요: 가격\z/, stopped { apple(version: '0.1.0') })
    def @apple.fetch_app_price_schedule = raise('the store is down')
    assert_equal 'the store is down', assert_raises(RuntimeError) { apple(version: '0.1.0') }.message
  end
end
