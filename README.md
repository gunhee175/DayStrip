<p align="center"><img src="docs/icon.png" width="128" alt="DayStrip 아이콘"></p>

# DayStrip

**0.2 업데이트:** 표시 시간 범위를 고를 수 있는 **설정 창(⌘,)** 이 생겼습니다. 시작·끝 시각을 슬라이더로 직접 지정하거나, 현재 시각선을 가운데에 고정하고 2–24시간 폭으로 볼 수 있습니다. **12시간제 표시**, **메뉴 막대 아이콘**, **Dock 아이콘 숨기기**도 추가했고, 좁은 너비(100pt 이하)에서는 시간 눈금을 숫자만 표시합니다. → [0.2 내려받기](https://github.com/gunhee175/DayStrip/releases/tag/v0.2)

**화면 가장자리에 오늘 하루를 세로 시간표로 보여 주는 macOS 네이티브 앱입니다.**
[Rectangle](https://rectangleapp.com)의 **Todo 모드**와 함께 사용하면, 작업 창과 겹치지 않는 고정 일정표로 활용할 수 있습니다.

<p align="center"><img src="docs/hero.svg" width="680" alt="DayStrip 배치 개념도"></p>

- 버전: **0.2**
- 지원 환경: Apple Silicon Mac, macOS 12 Monterey 이상
- 화면 모드: 현재 다크 모드만 지원

## 스크린샷

### 실제 사용 화면
![Rectangle Todo 모드로 화면 왼쪽에 DayStrip을 배치한 모습](docs/screenshot-main.png)

### 일정 상세 팝업
일정을 클릭하면 시작·종료 시각과 제목이 팝업으로 표시됩니다.

<img src="docs/screenshot-popup.png" width="435" alt="일정 클릭 시 상세 팝업">

## 주요 기능

- macOS **캘린더 앱의 일정**을 읽어 표시 (EventKit)
- 오늘 날짜, 현재 시각, 현재 시각선
- 표시 시간 범위 설정(**설정…**, ⌘,): 시작·끝 시각을 직접 지정하거나, 현재 시각선을 가운데에 고정하고 2–24시간(짝수) 폭으로 보기
- 세로 시간축, 종일 일정, 겹치는 일정 분할, 지난 일정 흐림 처리
- 일정 클릭 시 상세 팝업, 마우스를 올리면 도움말 표시
- 24시간·12시간제 전환, 메뉴 막대 아이콘, Dock 아이콘 표시 선택
- 표시할 캘린더 선택, 너비 조절, 좌·우 배치, 항상 위에 표시
- 일정 데이터는 기기 안에서 읽기만 하며, 수정하거나 외부로 전송하지 않음

## 설치

1. [Releases](../../releases/latest)에서 `DayStrip-v0.2-arm64.zip`을 내려받아 압축을 풉니다.
2. `DayStrip.app`을 **응용 프로그램** 폴더로 옮기고 실행합니다.
3. 본 앱은 Apple 공증(notarization)을 받지 않았으므로 처음 실행 시 차단될 수 있습니다.
   - macOS 13 이상: **시스템 설정 → 개인정보 보호 및 보안**에서 **그래도 열기**를 선택합니다.
   - macOS 12: **시스템 환경설정 → 보안 및 개인 정보 보호**에서 **확인 없이 열기**를 선택합니다.
4. 캘린더 접근 권한을 허용합니다.

## Rectangle Todo 모드 설정

1. DayStrip과 Rectangle을 실행합니다.
2. DayStrip을 활성화한 상태에서 Rectangle 메뉴의 **Use DayStrip as Todo App**을 선택합니다.
3. Todo 모드를 켜고, 사이드바 위치를 **왼쪽**으로 지정합니다.
4. Rectangle의 Todo 너비와 DayStrip 메뉴의 너비를 비슷하게 맞춥니다. (작성자 환경: Rectangle 2.0.6, 너비 100)

메뉴 항목의 이름과 위치는 Rectangle 버전에 따라 다를 수 있습니다.

## Google 캘린더 연동

DayStrip은 Google 캘린더에 직접 접속하지 않고 **macOS 캘린더를 통해** 일정을 읽습니다.

1. 캘린더 앱 → **설정 → 계정**에서 Google 계정을 추가합니다.
2. Google에서 추가한 일정이 바로 나타나지 않으면, 같은 화면에서 해당 계정의 **캘린더 새로 고침** 주기를 더 짧게 변경합니다.

Google Tasks(할 일)는 표시되지 않습니다.

## 소스에서 빌드

macOS 14 SDK 이상의 Xcode Command Line Tools가 필요합니다.

```bash
git clone https://github.com/gunhee175/DayStrip.git
cd DayStrip
bash Build.command
```

## 알려진 제한

- 읽기 전용입니다.
- Intel Mac용 빌드는 제공하지 않습니다.
- 빌드와 실행은 macOS 27 환경에서 확인했으며, 이전 버전 macOS에서의 동작은 아직 검증하지 않았습니다.

## 로드맵

### 화면과 사용성
- [ ] 라이트 모드
- [ ] 색상 테마
- [ ] 글자 크기 조절
- [ ] 가독성 연구 및 개선
- [x] ~~시간 범위 사용자 설정 (직접 지정 / 현재 시각 가운데 고정)~~

### 배치와 창 관리
- [ ] Rectangle 없이 macOS 기본 창 정렬과 호환
- [x] ~~좌·우 배치~~
- [ ] 상·하 배치
- [ ] Dock과 겹치는 상황에 대한 대응

### 일정 기능
- [ ] 일정 추가·수정·삭제
- [ ] 드래그로 일정 이동
- [ ] Google 캘린더 직접 동기화 (검토 중)
- [ ] Google 캘린더 동기화 속도 개선 방안 연구

### 플랫폼 확장
- [ ] Windows 이식 준비
- [ ] Android·iPhone 이식 (희망 사항, 기술 검토 전)

### plus
- [x] ~~앱아이콘을 dock이아닌 상단으로 이전~~
- [x] ~~시간단위 24시간-12시간 전환~~
- [ ] 최상단의 날짜, 시간 제거방안 검토
