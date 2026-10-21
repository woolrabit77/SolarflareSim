import json,pathlib,datetime,sys,os
os.environ.setdefault('MPLCONFIGDIR',str(pathlib.Path(__file__).resolve().parents[1]/'.runtime/matplotlib'))
sys.path.insert(0,str(pathlib.Path(__file__).resolve().parents[1]/'.runtime/python-libs'))
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import matplotlib.dates as dates
root=pathlib.Path(__file__).resolve().parents[1]
report=json.loads((root/'docs/validation/observational-comparison.json').read_text(encoding='utf-8'))
rows=report['rows']
times=[datetime.datetime.fromisoformat(r['observation_time'].replace('Z','+00:00')) for r in rows]
plt.rcParams.update({'font.size':10,'axes.spines.top':False,'axes.spines.right':False})
fig,axs=plt.subplots(2,1,figsize=(10,6),sharex=True,layout='constrained')
axs[0].plot(times,[r['proton_dynamic_pressure_npa'] for r in rows],color='#227c9d',lw=1.8)
axs[0].set_ylabel('Proton dynamic pressure (nPa)')
axs[0].set_title('NOAA upstream observations, propagated input snapshot (55 usable samples)',loc='left',weight='bold')
axs[1].plot(times,[r['app_pressure_balance_rp'] for r in rows],label='App prescribed-dipole pressure estimate',color='#b55220',lw=1.7)
axs[1].plot(times,[r['shue98_empirical_r0_rp'] for r in rows],label='Shue 1998 empirical boundary reference',color='#246b53',lw=1.7)
axs[1].set_ylabel('Sunward boundary distance (Earth radii)')
axs[1].legend(frameon=False,loc='upper left')
axs[1].xaxis.set_major_formatter(dates.DateFormatter('%H:%M',tz=datetime.timezone.utc))
axs[1].set_xlabel('Upstream measurement time (UTC), '+times[0].strftime('%Y-%m-%d'))
for ax in axs:ax.grid(alpha=.18)
fig.suptitle('Shape fidelity is NOT established: median boundary difference '+f"{report['median_abs_r0_difference_percent']:.2f}%",fontsize=13,weight='bold')
fig.savefig(root/'docs/validation/observational-comparison.png',dpi=170)
plt.close(fig)
text=f'''# 관측 데이터 비교 결과

**현재 화면이 실제 태양풍 운동과 자기권 모양을 재현한다고 검증되지 않았습니다.** GPU 가속 검증과 관측 일치 검증은 다릅니다.

NOAA의 실제 관측에 기반한 전파 입력 스냅샷에서 유효한 {report['samples']}개 표본을 사용했습니다. 관측 구간은 {report['first_time']}부터 {report['last_time']}까지입니다. 이 자료는 지표 입자 강수나 2D 유선 모양을 직접 측정한 자료가 아닙니다.

밀도 cm⁻³와 속도 km/s를 SI로 바꿔 계산한 동압은 독립 계산과 일치했습니다. 최대 상대 오차는 {report['dynamic_pressure_max_relative_error']:.3g}입니다. 그러나 앱의 정적 쌍극자 압력균형 경계와 Shue(1998) 경험적 경계의 차이는 중앙값 {report['median_abs_r0_difference_percent']:.2f}%였습니다. Shue 경계도 별도의 경험 모델이며 직접 관측된 정답은 아닙니다.

![입력 동압과 경계 위치 비교](validation/observational-comparison.png)

현재 앱은 자기권 전류, 충격파 감속·가열, 자기 재연결 및 자기꼬리 형성을 풀지 않습니다. 따라서 스칼라 입력을 맞추거나 원래 코드와 GPU 결과가 일치하더라도, 실제 전역 태양풍 모양·극지방 유입·위도별 강수를 재현했다고 볼 수 없습니다. 지구 뒤쪽 자기장은 태양풍에 의해 자기꼬리로 늘어나며, 영향이 거의 없는 구간이 아닙니다.

위도별 그래프는 실제로 계산된 2D 시험 입자의 표면 충돌을 모은 결과입니다. 실제 지구의 관측 위도 분포와 맞춘 그래프가 아닙니다. 새 네이티브/CUDA 커널은 원래 지정 외부장 계산을 가속하며 모델 자체의 이 한계를 바꾸지 않습니다.

입력 가정: 양성자 동압만 사용(알파 입자 보정 없음), 측정되지 않은 전자 온도는 이온 온도와 같다고 가정, 자기장 성분은 오른손 좌표 변환을 사용, 전체 3D 관측 속도를 재현하지 않음. 원본 JSON과 SHA256은 validation/observations에 보관했습니다. 수치별 비교는 validation/observational-comparison.json에 있습니다.

근거: [NOAA 전파 입력 자료](https://services.swpc.noaa.gov/products/geospace/propagated-solar-wind-1-hour.json), [Shue 외 1998 원 논문](https://agupubs.onlinelibrary.wiley.com/doi/abs/10.1029/98ja01103), [NASA 자기권과 자기꼬리](https://science.nasa.gov/blogs/the-sun-spot/2023/09/26/earths-magnetosphere-and-plasmasheet/).
'''
(root/'docs/OBSERVATIONAL_VALIDATION.md').write_text(text,encoding='utf-8')
print('Observation comparison figure and report saved.')
