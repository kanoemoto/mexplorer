# Changelog

이 프로젝트의 주요 변경사항을 기록한다. 형식은 [Keep a Changelog](https://keepachangelog.com/) 기반.

## [Unreleased]
- (다음 작업을 여기에 기록)

## [0.1.0] - 2026-09-12
첫 버전 태그. ForkLift 스타일 듀얼 패인 파일 관리자의 핵심 기능 완성 + 완전 네이티브 크롬.

### Added
- 듀얼 패인 파일 관리: 복사·이동·휴지통·생성·이름변경·압축(zip)·복제·가상본, 이름 자동 유일화
- Finder식 컨텍스트 메뉴(아이콘 포함) + 항목 표시 커스터마이즈
- QuickLook 프리뷰 + 메타정보, 다중 선택 요약, 훑어보기 패널
- 사이드바: 드라이브(용량 2자리·언마운트)/즐겨찾기(폴더 심볼·드래그 등록)/최근/워크스페이스/태그
- 재귀 파일명·정규식 검색(취소 가능), 폴더 용량 계산, 배치 리네임(찾기·바꾸기/접두·접미/순번)
- 워크스페이스(저장된 듀얼 패인 레이아웃), 세션 복원, 로그인 시 실행
- 썸네일, 얼라이어스 표시, .DS_Store 표시, 작업 완료 사운드
- 탭형 설정 창(General/Appearance/Control/Sidebar/Search/Shortcuts/Advanced/About)
- 단축키 편집기(녹화), 전역 핫키(창 토글), 메뉴바 아이콘, Dock 숨김
- 최초 실행 권한 온보딩
- 5개 언어(영어 기본·한국어·일본어·독일어·스페인어) 런타임 전환
- 영역 경계 드래그 리사이즈 + 센터 마그넷, 컬럼 헤더 커스터마이즈, 상태 바
- ForkLift식 복사/이동 진행 패널(크로스 볼륨 바이트/항목 진행·취소)
- 완전 네이티브 크롬: NavigationSplitView + 시스템 툴바 + 네이티브 검색(macOS 26 Liquid Glass 자동)

### Fixed
- macOS 26 초기 렌더링 문제
- SettingsStore init 중 didSet 재귀 초기화 크래시
- 디바이더 드래그 떨림 및 Table의 클릭 가로채기(오버레이 배치로 해결)

[0.1.0]: https://example.com/mexplorer/releases/tag/v0.1.0
