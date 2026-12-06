# MagicWar AI art import

## WebGPT (ChatGPT + Windows MCP)

1. Chrome에서 chrome://extensions 를 열고 개발자 모드를 켠다.
2. 압축해제된 확장 프로그램 로드를 선택하고 C:\15_MagicWar\tools\ai_art\browser 를 지정한다.
3. ChatGPT에서 생성된 이미지 자체를 우클릭하고 Save image to MagicWar inbox 를 선택한다. 필요하면 페이지를 새로고침한다. 해당 기능은 사용자가 선택한 이미지만 읽으며 채팅 전체를 수집하지 않는다.
4. Chrome의 다운로드 위치 아래 MagicWarInbox 에 PNG가 저장된다. 기본 다운로드 위치는 사용자 Downloads 폴더다. Chrome의 이미지 URL 또는 접근 정책에 따라 실패할 수 있으므로 공식 다운로드 기능을 대체 경로로 사용한다. 원본 해상도가 필요한 경우 공식 다운로드 파일을 우선한다. 확장의 캔버스 변환은 화면에 제공된 이미지의 픽셀을 PNG로 저장하며 원본 파일 바이트 보존을 보장하지 않는다.
5. WebGPT 터미널에서 수신 파일을 확인하고 정확한 파일을 선택한다.

    python -B tools/ai_art/import_asset.py list
    python -B tools/ai_art/import_asset.py import "C:\Users\USERNAME\Downloads\MagicWarInbox\123.png" art/environment/example.webp

다운로드 위치가 다르면 list 앞에 --inbox "경로"를 지정한다. 새 파일이 실제로 나타나기 전에는 적용 완료가 아니다. 사용자가 다운로드를 직접 해야 할 수 있다. 이 확장은 브라우저 설치 및 실제 ChatGPT 이미지 다운로드 검증이 별도로 필요하다.

## Codex (local)

실제 사용 가능한 이미지 생성 도구를 확인하고 로컬 PNG 원본을 확보한다. 다운로드 수신함에 의존하지 않는다. 동일한 가져오기 명령에 실제 원본 경로를 넘긴다.

    python -B tools/ai_art/import_asset.py import ".design/example.png" art/troops/example.webp

## Common

- 아트 가이드 및 실제 참조 이미지에 맞는 후보만 선택한다.
- 필요한 크롭, 알파 정리, 셀 정렬은 가져오기 전에 수행한다.
- 대상은 art/ 내부 WebP만 허용하며 기본적으로 기존 파일을 덮어쓰지 않는다.
- 원본은 .design/ai_art/sources 아래 SHA-256 이름으로 보관한다. 원본 해시 및 WebP 해시를 출력한다. 기존 변환 도구로 RGBA 일치 여부를 검증한다.
- 가져오기는 이미지 파일 저장까지 수행한다. 충돌, 가림, 씬/코드 참조는 에이전트가 실제 수정한다.
- 유료 API는 설정하지 않았다. 로컬 생성기도 설치하지 않았다.
- 검증: python -B tools/ai_art/test_import_asset.py
