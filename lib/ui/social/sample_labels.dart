import 'package:easy_localization/easy_localization.dart';

// 샘플 데이터와 사용자가 직접 쓴 문구가 같아도 실제 사용자 입력은 번역하지 않는다.
String sampleLabel(String owner, String value) {
  if (!owner.startsWith('mock_user_') &&
      owner != 'group_dev_moldo' &&
      owner != 'group_morning_miracle' &&
      owner != 'group_book_club') {
    return value;
  }
  return switch (value) {
    '지은' => 'sample.name0'.tr(),
    '민수' => 'sample.name1'.tr(),
    '태현' => 'sample.name2'.tr(),
    '서윤' => 'sample.name3'.tr(),
    '준우' => 'sample.name4'.tr(),
    '혜원' => 'sample.name5'.tr(),
    '동현' => 'sample.name6'.tr(),
    '소희' => 'sample.name7'.tr(),
    '우진' => 'sample.name8'.tr(),
    '다은' => 'sample.name9'.tr(),
    '플러터 UI 코딩 중 💻' => 'sample.activity0'.tr(),
    '토익 기출문제 풀이 📝' => 'sample.activity1'.tr(),
    '인문학 도서 완독 도전 📖' => 'sample.activity2'.tr(),
    '피그마 랜딩페이지 기획 🎨' => 'sample.activity3'.tr(),
    '수학 II 개념 인강 📐' => 'sample.activity4'.tr(),
    '알고리즘 백준 골드 달성 🚀' => 'sample.activity5'.tr(),
    '하루 다이어리 정리 ✍️' => 'sample.activity6'.tr(),
    '소설 해리포터 읽기 📚' => 'sample.activity7'.tr(),
    '중국어 단어 100개 암기 🀄' => 'sample.activity8'.tr(),
    '모바일 디자인 시스템 가이드 제작 📱' => 'sample.activity9'.tr(),
    '오늘 안에 꼭 레이아웃 끝낸다!' => 'sample.status0'.tr(),
    '목표는 3시간 몰입하기' => 'sample.status1'.tr(),
    '하루 한 권 읽기 실천 중' => 'sample.status2'.tr(),
    '집중 안되면 물 한 잔 마시기' => 'sample.status3'.tr(),
    '이번 시험 꼭 1등급!' => 'sample.status4'.tr(),
    '머리 쥐나기 일보직전이지만 화이팅' => 'sample.status5'.tr(),
    '잔잔하게 생각 정리하는 시간' => 'sample.status6'.tr(),
    '책 속에 답이 있다' => 'sample.status7'.tr(),
    '하루 한 걸음씩 꾸준히' => 'sample.status8'.tr(),
    '레퍼런스 찾다가 시간 다 갔네..' => 'sample.status9'.tr(),
    '모여서 각자 코딩 (모각코) 💻' => 'sample.room0'.tr(),
    '새벽 6시 미라클 모닝 ☀️' => 'sample.room1'.tr(),
    '인문학 책 읽기 방 📖' => 'sample.room2'.tr(),
    '플러터, 백엔드 등 개발 직군 모여서 빡공합시다! 50분 몰두 룰.' => 'sample.intro0'.tr(),
    '아침 일찍 일어나 독서 및 공부 루틴을 형성하는 방입니다. 승인제 운영.' => 'sample.intro1'.tr(),
    '하루 45분 독서 몰두. 한 줄 방명록으로 독서 노트를 공유해요.' => 'sample.intro2'.tr(),
    '유튜브 마왕 📱' => 'sample.boss0'.tr(),
    '침대 슬라임 🛌' => 'sample.boss1'.tr(),
    '웹툰 정령 💻' => 'sample.boss2'.tr(),
    '인스타 골렘 📸' => 'sample.boss3'.tr(),
    '게으름 드래곤 🐉' => 'sample.boss4'.tr(),
    '오늘 목표는 2시간 채우기!' => 'sample.message0'.tr(),
    '보스 물리치고 꼭 젬 받아요 다들 💥' => 'sample.message1'.tr(),
    '뽀모도로 타이머 시작합니당' => 'sample.message2'.tr(),
    '독서 몰입 완료! 머리가 맑아지네요 🌱' => 'sample.message3'.tr(),
    '오늘도 지각 안하고 출첵 완료!' => 'sample.message4'.tr(),
    '오늘 빌드 에러 다 잡고 갑니다.' => 'sample.note0'.tr(),
    '반갑습니다! 코딩 50분 집중 화이팅해요.' => 'sample.note1'.tr(),
    '지각하면 오늘 하루 반성하기!' => 'sample.note2'.tr(),
    _ => value,
  };
}

String monsterLabel(String name) => switch (name) {
      '침대요정 🛌' => 'sample.sleepy'.tr(),
      '유튜브 마왕 📱' => 'sample.boss0'.tr(),
      '침대 슬라임 🛌' => 'sample.boss1'.tr(),
      '웹툰 정령 💻' => 'sample.boss2'.tr(),
      '인스타 골렘 📸' => 'sample.boss3'.tr(),
      '게으름 드래곤 🐉' => 'sample.boss4'.tr(),
      _ => name,
    };
