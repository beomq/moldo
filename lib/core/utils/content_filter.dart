class ContentFilter {
  // 개인정보 및 연락처 패턴 정규식
  static final RegExp _emailRegExp = RegExp(
    r'[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}',
    caseSensitive: false,
  );

  static final RegExp _phoneRegExp = RegExp(
    r'(010|011|016|017|018|019)[- .]*\d{3,4}[- .]*\d{4}',
  );

  // 7자리 이상의 연속된 숫자는 계좌번호, 전화번호, 핀번호 등으로 판단하여 차단
  static final RegExp _consecutiveDigitsRegExp = RegExp(r'\d{7,}');

  // 카카오톡 오픈프로필 및 기타 유도성 링크
  static final RegExp _kakaoLinkRegExp = RegExp(
    r'(open|pf)\.kakao\.com',
    caseSensitive: false,
  );

  // 스팸, 음란물, 도박성 광고 키워드 목록
  static const List<String> _restrictedKeywords = [
    '조건만남',
    '출장안마',
    '출장만남',
    '사설토토',
    '성인물',
    '바카라',
    '슬롯머신',
    '카지노',
    '리딩방',
    '수익보장',
    '고수익',
    '투자대행',
    '성인인증',
    '오피',
    '성인광고',
  ];

  // 욕설 및 비속어 목록 (마스킹 처리 대상)
  static const List<String> _slangKeywords = [
    '시발',
    '씨발',
    '개새끼',
    '병신',
    '엠창',
    '썅',
    '좆',
    '지랄',
    '존나',
    '개소리',
    '닥쳐',
    '느금마',
    '개세끼',
    '찌질이',
    '또라이',
  ];

  /// 연락처 정보, 카톡 링크, 스팸성 광고 등 전송 자체를 [완전 차단]해야 할 내용이 있는지 검사합니다.
  static bool hasRestrictedContent(String text) {
    final cleaned = text.replaceAll(RegExp(r'\s+'), ''); // 공백 제거 후 밀착 검사

    // 1. 이메일 검출
    if (_emailRegExp.hasMatch(text)) {
      return true;
    }

    // 2. 전화번호 검출
    if (_phoneRegExp.hasMatch(text) ||
        _consecutiveDigitsRegExp.hasMatch(cleaned)) {
      return true;
    }

    // 3. 카카오톡 링크 검출
    if (_kakaoLinkRegExp.hasMatch(text)) {
      return true;
    }

    // 4. 스팸 광고성 키워드 검출
    for (final word in _restrictedKeywords) {
      if (cleaned.contains(word)) {
        return true;
      }
    }

    // 5. 카카오톡 ID 유추 차단 (예: "카톡: abc1234", "카카오톡 아이디" 등)
    if (text.contains('카톡') ||
        text.contains('카카오톡') ||
        text.contains('kakao')) {
      // 카톡 언급 후 영어/숫자 혼합 형태가 오면 차단
      final kakaoIdPattern = RegExp(r'(카톡|카카오톡|kakao|id|아이디).*?[a-zA-Z0-9]{4,}',
          caseSensitive: false);
      if (kakaoIdPattern.hasMatch(text)) {
        return true;
      }
    }

    return false;
  }

  /// 욕설 및 비속어를 `***` 로 필터링하여 안전한 텍스트로 치환합니다.
  static String cleanText(String text) {
    String result = text;
    for (final slang in _slangKeywords) {
      // 정규식을 활용하여 띄어쓰기나 변칙이 섞인 욕설도 치환할 수 있게 정교화
      final pattern = slang.split('').join(r'\s*');
      final regExp = RegExp(pattern, caseSensitive: false);
      result = result.replaceAll(regExp, '*' * slang.length);
    }
    return result;
  }
}
