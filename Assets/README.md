# 앱 아이콘

`AppIcon.png`(1024×1024)를 이 폴더에 두면 `scripts/make-app.sh`가 빌드할 때
`AppIcon.icns`로 변환해 번들에 넣고 `Info.plist`에 `CFBundleIconFile`을 추가한다.
파일이 없으면 아이콘 없이 그냥 빌드된다.

    ./scripts/make-icon.sh            # .icns만 따로 만들어 보기
    ./scripts/make-app.sh             # 번들까지 (아이콘 자동 포함)

## 규격

- **1024 × 1024**, PNG, 알파 채널 포함, sRGB
- macOS 아이콘은 캔버스를 꽉 채우지 않는다.
  가운데에 **약 824×824** 크기의 둥근 사각형(스퀘어클)을 놓고 사방에 **약 100px** 여백을 둔다.
  모서리 반경은 본체 폭의 약 22%(≈185px). 꽉 채우면 Dock에서 다른 앱보다 커 보인다.
- Apple의 "macOS Production Templates"(Figma/Sketch/Photoshop)에 이 그리드가 들어 있다.

시스템 아이콘(Terminal/Mail/Notes)을 1024로 펴서 실제로 재보면 셋 다 동일하다.
완전 불투명 영역 816×816 / 사방 여백 104px, 그림자는 아래로 ~20px 더 번진다.
(824/100은 안티에일리어싱 가장자리까지 포함한 값)
