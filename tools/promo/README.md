# 소개 영상 만들기

약 80초짜리 소개 영상(`build/promo/SolarWindLab-promo.mp4`)을 실제 앱 화면으로 만듭니다.

| 파일 | 역할 |
| --- | --- |
| `director.gd` | 앱을 띄워 장면별 동작(위성 ON/OFF, 폭풍 프리셋, 스케줄 기록, 반복 실행, 비교, 테마)을 자동으로 실행 |
| `record.sh` | Godot Movie Maker로 장면 클립을 1920×1080·30 fps로 녹화 → `.runtime/promo/clips/` |
| `storyboard.json` | 장면 순서, 사용할 클립 구간, 확대 영역, 자막, 내레이션 문장 |
| `make_video.py` | 내레이션 음성(edge-tts, 무료) 생성, 확대·자막·카드 합성, 인코딩, 음성 합치기 |

## 다시 만들기

```powershell
python -m venv .runtime/promo-venv
.runtime/promo-venv/Scripts/python -m pip install edge-tts imageio-ffmpeg pillow numpy
bash tools/promo/record.sh                                       # 녹화 중에는 창이 화면을 덮습니다
.runtime/promo-venv/Scripts/python tools/promo/make_video.py all # 음성 생성 + 렌더
```

자막·내레이션만 고쳤다면 `record.sh` 없이 `make_video.py all`만 다시 실행하면 됩니다(바뀐 문장의 음성만 새로 받습니다).
목소리는 `storyboard.json`의 `voice`(`ko-KR-SunHiNeural`, `ko-KR-InJoonNeural`, `ko-KR-HyunsuMultilingualNeural`)와 `rate`로 바꿉니다.

## 결과물(`build/promo/`)

- `SolarWindLab-promo.mp4` — 자막(화면에 새김) + 내레이션
- `SolarWindLab-promo-novoice.mp4` — 같은 영상, 소리 없음(다른 음성 프로그램이나 배경음악을 직접 넣을 때)
- `SolarWindLab-promo.srt` — 자막 파일, `narration.txt` — 시작 시각이 붙은 내레이션 대본, `narration.wav` — 내레이션만
