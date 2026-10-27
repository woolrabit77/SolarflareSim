# 물리 신뢰도 작업의 완료 감사

2026-10-27. `agents/CODEX_SHIELD_FIDELITY_PROMPT.md`의 각 요구를 현재 소스·실행 로그·원자료와 대조했다. 내부 게이트 기준 미달과 중단된 기준 실행의 부분 결과를 보존한다. [요청된 7항 보고](SHIELD_FIDELITY_RESULT.md), [근거 파일 일관성 기록](validation/shield-fidelity-final-audit.json).

| 요구 | 현재 근거 | 결과 |
|---|---|---|
| 시작 상태·기존 기능 유지 | `b9351c0` 사전 상태 커밋, 진공 기본값, 실험실과 `--classic` 시작 기록 | 구현·기록 완료 |
| A-1 총압·압축2·Shue α0.58·영상 규칙·장 안팎 | `scripts/shield/confined_field.gd`, `scripts/physics/fields.gd`, 장 해석·내외부 검사 로그 | 구현·검사 완료 |
| 원천 형상·토로이드·미도착·폭풍·중첩 근사 | 원천별 Float64 경계, 코 도착 판정, 내부 위성 진공 규칙, 형상/상태별 검사 | 구현·검사 완료; 중첩 코 근사 문서화 |
| A-2 네이티브 배열50–59·상수표·커널 재생성·빌드 | `native_accelerator.gd` 이름표·60개 상수, `kernel_model.h`, `kernel_source.h`, native-build 로그 | 빌드·GDScript/CPU/CUDA 일치 완료 |
| 경계 부분 단계 길이 제한 | GDScript `boundary_length_scale`, 네이티브 `shield_length`, 경계 관련 검사 | 구현·검사 완료 |
| A-3 곡면64점·에너지 분포 | `shield-fidelity-fields.json`, `shield-energy-diagnostic.json` | 중앙값0.560583·p95 0.905288; IMF0 최대상대변화3.44e-15 |
| A-4 진공 불변 | 기존 작은 칸 OFF54/ON0, run72/0, native25/0, lab22/0 | 기존 결과 유지 |
| A-4 노출면 플럭스 | `shield-exposure-probe.json` | 1.63923e12 vs1.57918e12 m⁻²s⁻¹; 95% 기준 통과 |
| A-4 내부게이트 거의0 | `shield-inner-gate-refinement.json`, 새 검사37/1 | **미달**: dt0.25·퇴역0에도 OFF/ON 각6개, 기준≤1 유지 |
| A-5 곡선 첫 통과·길이×1m×시간·η·메타데이터 | 엔진·커널·측정별 내보내기, 첫 통과 중복 방지 검사 | 구현·검사 완료; 방사0.3Rp 오프셋 명시 |
| B-1 원관측114행·좌표·경험식·PNG | OMNI JSON/CSV/PNG/SVG, 공개 논문 수식 출처 | 중앙값8.40845%·최대15.92674%, 중앙값≤10% 통과 |
| B-1 같은 사건의 반사 위치 | `shield-omni-turning.json` | 64중63 첫 반사·퇴역0; 반경/경계 중앙값0.999101; 냉각 빔 진단 범위 |
| B-2 공개 논문·두 모델·관측량 구분 | Wieser2010 DOI·입력 가정, lunar JSON·beam JSON | 근사 실행 완료; ENA>50%와 양성자 약0%의 불일치·관측량 차이 보고 |
| C-1 퇴역>5%·최대2회·최종dt·제외 | `cell_job.gd`, 칸별 attempts·final_dt_s·retirement_ratio, 검사 | 구현·실제 실행 기록 완료 |
| C-2 seed5/OFF400/tracers300·별도 미리보기 | `experiment.gd`, UI 설정·결과 귀속 라벨·검사 | 구현·검사 완료 |
| C-3 η옆 신뢰도·낮음 회색/참고·화면만구간절단 | `shield_lab.gd`, 집계 raw/display 구간, UI·통계 검사 | 구현·검사 완료 |
| C-4 두 모델·그래프·최소표·적용영역 | 모델별 조건/집계/범례/최소표, 적용영역 카드와 UI 검사 | 구현·검사 완료; 노출은 가둔 모델만 정의 |
| C-5 30초 단언 제거·시간기록 유지 | shield_lab_tests 소스·최종22/0 로그의 실행 시간 | 완료 |
| D 축·예상시간·순서대로4축소 | plan.json·estimate 단계, 기준 실행 문서 | 2880칸110.325h→1710칸45.337h; 추가 임의 축소·표본 약화 없음 |
| D 백그라운드·주기저장·중단부분보존 | 원본 CP95칸·CSV95행·실행 로그·run-status.json | **중단 부분 결과**: 비교30+격자65, 누적저장14994.665s, 미완료1645 |
| D 6시간 한도·종료 상태 | 원래 절대 기한·세션 소실·프로세스0·CP SHA 결박 | 한도 설정 구현; **정상6시간 종료 시각·원인은 미확인**. 기한 경과 후 추가 입자 계산 없음 |
| D CI/평균/이론 최소값·모델·제외·영역·한계 | SHIELD_REFERENCE_RUN.md·analysis/minimum CSV/JSON·이론114/192점 | 완료점의 표와 미확인 조건 구분; 이론으로 결측 입자값 대체하지 않음 |
| 지정 세 모멘트의 같은 조건 비교 | 12Rp Quiet·반폭2Rp·두모델·각5seed의30칸 | 1e20: 참고77.08775/82.52325%; 다른두모멘트 참고100/100%, 제외 명시 |
| 비교 이론1.45e21의 조건 확인 | analysis.comparison_theory의 두 보호폭 | 반폭1Rp1.44811e21, 지정2Rp3.27373e21; 조건 차이 기록 |
| 문서·검사 파일별 회귀·커밋 단위 | README·PHYSICS·SHIELD_LAB·TESTS·RESULT·Git 로그 | 45파일: 실행통과42·headless생략2·새 기준실패1, 모든 파일의 실제 로그 대조 |
| 배포 EXE·네이티브·이전화면 | release JSON과 현재 파일 SHA256, 두 화면 시작 exit0 | 파일·시작 검증 완료; 렌더 캡처와 실제 사용자 조작은 미확인 |
| 독립 검토 | SHIELD_FIDELITY_REVIEW.md | Standards/Spec 후속 검토까지 추가 지적0; 물리 미달은 유지 |
| 금지 사항·해석 범위 | 변경 파일·실행 경로·논문 출처·보고 문장 | 계수/기준 조절·새 라이브러리 설치 없음. 지정장2D3V·곡면/운동론/자기초 한계 명시 |

원본 CP의 `complete=false`, `cancelled=false`는 수정하지 않았다. 별도 `run-status.json`이 SHA256으로 원본을 식별하고 중단 관측만 기록한다. 최종 분석과 CSV의 입자 칸95개가 동일하며, 새 계산으로 채운 값은 없다. JSON 재직렬화의 작은 소수 표현 차이는 감사 JSON에 기록했다. 물리 검사 기준과 허용오차는 바꾸지 않았다.

실행이 끝난 뒤 확인할 수 없었던 시간과 조건을 완료값으로 채우지 않는 것이 이 전달본의 검증 경계다.
