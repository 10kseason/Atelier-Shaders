# 루나의 아틀리에 셰이더

설산의 크리스마스 마을을 위해 만든 Minecraft Java용 Iris 셰이더팩입니다. 일반판과 광선 추적을 넣은 울트라, 두 가지가 있습니다.

[울트라 1.6.0 ZIP 다운로드](https://github.com/10kseason/Atelier-Shaders/releases/download/Stable1.6.0/LunaAtelier-Shader-Ultra-1.6.0.zip) · [1.6.0 릴리스 노트](https://github.com/10kseason/Atelier-Shaders/releases/tag/Stable1.6.0) · [일반판 1.2 릴리스](https://github.com/10kseason/Atelier-Shaders/releases/tag/stable1.2)

[울트라 호환 텍스처팩 Vanilla128 PBR full-v3 다운로드](https://github.com/10kseason/Atelier-Shaders/releases/download/Stable1.5.1/Vanilla128-PBR-full-v3.zip) · 선택 설치 · `resourcepacks` 폴더

## 울트라 1.6.0

ZIP을 풀지 않고 `shaderpacks` 폴더에 넣은 뒤 Iris에서 선택하세요. 처음에는 **울트라** 프로필로 시작하며 **LunaSR은 기본으로 꺼져 있습니다.**

| 사용 목적 | 프로필 | LunaSR | 이펙트 해상도 |
|---|---|---|---|
| 세밀한 조명과 선명한 효과 | 맥스 (품질) | 성능 (50%) | 선명 |
| 이동 중 부하 줄이기 | 맥스 (최적화) | 성능 (50%) | 절약 |

- **LunaSR**은 블록의 원래 색상과 깊이를 이용해 조명과 반사를 복원합니다. 연기, 안개, 폭발과 빛 번짐의 해상도를 별도로 조절할 수 있습니다.
- **두 맥스 프로필**은 패스 트레이싱, 입체 구름, 출렁이는 물과 식생 시뮬레이션을 함께 켭니다. 사진 찍기 프로필에서는 풀 패스 트레이싱과 수면 시뮬레이션이 꺼집니다.
- **빛과 환경** 메뉴에서 유리·얼음 분광, 충격파 연동, 눈의 명암 적응과 동적 물고임을 조절하세요.
- **풀, 가지, 깃발** 메뉴에서 밟힌 풀과 바람에 흔들리는 가지, 천의 움직임을 설정합니다. 달빛 깃발은 해당 블록을 제공하는 아틀리에 모드가 필요합니다.

별도 모드 없이 마법 효과를 보려면 **마법 효과 → 저절로 보여주기 → 폭발**을 선택하세요. 마법 충격파는 주변 연기를 밀고 수면에 파문을 만듭니다. 일반 TNT와 크리퍼 폭발은 감지하지 않습니다.

[울트라 1.6.0 사용 안내](ultra/README.ko.txt) · [이전 정식 릴리스](https://github.com/10kseason/Atelier-Shaders/releases/tag/Stable1.5.1)

## 울트라 1.5.1

**지하 용암의 붉은 안개가 벽이나 지면 너머로 새는 문제를 수정했습니다.** 용암과 다른 광원의 빛을 분리해, 화면에 보이는 용암 표면에만 안개를 더합니다. 등불과 모닥불의 안개는 그대로 유지됩니다.

1.5.1에서는 맥스와 사진 찍기가 같은 최고 화질을 사용했습니다. 두 프리셋의 아웃포커스(DOF)는 꺼져 있었으며 그림자 지도 해상도는 8192, 간접광 광선은 8개였습니다.

- **빛과 그림자** — 가까운 계단과 반 블록의 빈 공간을 광선이 통과합니다. 등불의 부드러운 그림자와 색유리 투과광, 금속과 얼음의 2차 반사를 더했습니다.
- **눈과 물** — 바람과 등불에 따라 달라지는 눈, 발자국, 수중 굴절과 전반사, 물가의 거품을 표현합니다.
- **하늘과 화면** — 달무리와 선독, 높은 곳에서 보이는 운해, 폭풍 구름과 번개를 추가하고 밝은 부분의 색과 움직일 때의 잔상을 다듬었습니다.

이전 버전의 설정과 표현 범위는 [울트라 1.5.1 사용 안내](https://github.com/10kseason/Atelier-Shaders/blob/Stable1.5.1/ultra/README.ko.txt)를 참고하세요.

## 울트라 1.4.1

- 일반 얼음 너머로 푸른빛이 감돌고 얼음 속에 금, 서리, 공기 방울이 보입니다. **재질 → 얼음 투명도**의 기본값은 0.75입니다. 0으로 설정하면 예전 얼음으로 돌아갑니다.
- 물과 얼음에 화면 밖 구름과 밤하늘이 비칩니다. 물의 깊이에 따라 색과 굴절이 달라지고, 웅덩이는 가장자리부터 마릅니다.
- 나뭇잎 사이로 비치는 역광, 눈에 퍼지는 등불 빛, 지형을 따라 흐르는 안개와 눈가루를 다듬었습니다. 비가 갠 뒤에는 낮은 해를 등지고 무지개를 찾아보세요.
- **빛과 대기** 메뉴에서 추가 간접광과 근거리 등불 그림자 등을 조절할 수 있습니다.

일반판은 1.2 그대로입니다. 아래 사진과 프레임 기록은 이전 버전 기준입니다.

![조약돌 틈부터 쌓이는 눈, 울트라 1.3과 제작 중인 128×128 텍스처팩](docs/images/ultra-cobble-snow.jpg)

![저녁의 도리이, 울트라 1.3](docs/images/ultra-torii.jpg)

![눈 내리는 밤의 광장, 울트라 1.2](docs/images/ultra-snow.jpg)

![석양과 입체 구름, 울트라 1.2](docs/images/ultra-clouds.jpg)

![비 오는 밤의 광장, 울트라 1.1과 SPBR 텍스처팩](docs/images/ultra-rain.jpg)

![얼음 호수의 저녁, 울트라](docs/images/ultra-ice.jpg)

| 일반판 | 울트라 |
|---|---|
| ![오로라가 뜬 마을](docs/images/standard-night.jpg) | ![산장 거실](docs/images/ultra-room.jpg) |
| ![눈 내리는 광장](docs/images/standard-snow.jpg) | ![온천](docs/images/ultra-bath.jpg) |
| ![은하수](docs/images/standard-milkyway.jpg) | ![온천 바닥의 물결 빛](docs/images/ultra-caustics.jpg) |

## 울트라 1.3에서 달라진 것

- **눈과 빗물이 요철을 따라 찹니다.** LabPBR 텍스처팩의 높이 정보를 읽어 돌 사이 틈부터 쌓이고 고입니다. 눈 가장자리는 텍스처팩 해상도에 맞춰 고와집니다.
- **구름 그림자**가 땅을 지나가고, 벽에는 빗물이 흐릅니다.
- **블록 색 변화:** 넓은 땅과 나뭇잎에 은은한 농담을 넣어 반복이 덜 보입니다.
- 색 있는 블록의 그림자 가장자리에 그 블록 색이 묻던 문제를 고쳤습니다.
- **맥스가 가벼워졌습니다.** 그림자 지도를 8192에서 4096으로 바꿨습니다. CPU 렌더링 시험에서 프레임당 시간이 43% 줄었고, 비교 화면에서 차이는 거의 보이지 않았습니다. 8192는 '사진 찍기'에 남아 있습니다. RTX 4060 Ti, QHD에서는 평균 40~50프레임이던 것이 60프레임을 넘었습니다.

## 1.2에서 달라진 것

- **두 팩 모두:** 은하수와 별똥별, 웅덩이와 물의 빗방울 파문, 창문의 물방울과 성에, 가까이 떠다니는 눈송이와 바람에 쓸리는 눈가루
- **울트라:** 속이 찬 입체 구름, 지붕과 울타리 모서리에 쌓이는 눈, 물속에 일렁이는 빛, 갑옷과 도구의 금속 광택, 더 빨라진 아웃포커스 초점

새 효과는 설정에서 하나씩 끌 수 있습니다.

## 무엇을 고를까

| | 일반판 `standard/` | 울트라 `ultra/` |
|---|---|---|
| 대상 | 내장 그래픽부터 | 외장 그래픽카드, OpenGL 4.3 |
| 간접광 | 게임의 밝기 값으로 계산 | 블록 격자에 광선을 쏘고 잡티 제거 |
| 등불 | 따뜻한 한 가지 색 | 등불마다 다른 색, 벽에 막힘 |
| 반사 | 하늘과 화면에 보이는 풍경 | 화면 밖 블록까지 |
| 텍스처팩 | 그림만 | LabPBR 재질: 요철, 거칠기, 금속, 발광, 파인 틈 |
| 그 밖 | 오로라, 은하수, 네모 구름, 눈송이, 웅덩이, 온천 물빛 | 일반판 전체 + 입체 구름, 쌓이는 눈, 번지는 그림자, 표면 요철, 온천 김, 밝기 적응, 아웃포커스 |

이전 버전에서 RTX 4060 Ti, QHD, '맥스'로 측정한 기록입니다. 울트라 1.3은 프레임 제한 120에서 평균 60프레임을 넘었고 울트라 1.0은 40~50프레임이었습니다. 1.6.0의 게임 내 프레임은 아직 확인하지 않았습니다.

### LabPBR 텍스처팩

**Vanilla128 PBR full-v3**는 울트라와 함께 사용할 수 있는 128×128 리소스팩입니다. Minecraft Java 26.4.1용으로 제작했으며 팩 형식은 104입니다. 마인크래프트 기본 텍스처 348종과 루나의 아틀리에 모드용 68종을 담았습니다. 392종에는 LabPBR 1.3 노멀·스페큘러 맵이 있고, 유리와 발광 소재 등 24종에는 색상 텍스처만 있습니다.

울트라 1.5.1의 지형 셰이더로 392종의 거칠기 값을 확인했습니다. 실제 게임에서의 조합과 성능은 아직 확인하지 않았습니다.

울트라는 [LabPBR](https://shaderlabs.org/wiki/LabPBR_Material_Standard) 텍스처팩의 재질 정보를 읽습니다. [SPBR](https://modrinth.com/resourcepack/spbr) 23.1로 확인했습니다. 재질 정보가 없는 블록은 그림의 명암으로 요철을 만듭니다. 1.2부터 몹, 갑옷, 손에 든 아이템의 재질도 읽습니다. 텍스처팩이 없어도 철, 금, 구리, 다이아몬드, 네더라이트 장비에는 주변이 비칩니다.

## 설치

ZIP은 압축을 풀지 않고 게임 폴더에 넣습니다. 울트라만 사용해도 됩니다.

| 다운로드 | 넣을 폴더 | 게임에서 적용하는 방법 |
|---|---|---|
| [울트라 1.6.0](https://github.com/10kseason/Atelier-Shaders/releases/download/Stable1.6.0/LunaAtelier-Shader-Ultra-1.6.0.zip) 또는 [일반판 1.2](https://github.com/10kseason/Atelier-Shaders/releases/tag/stable1.2) | `shaderpacks` | 그래픽 API를 OpenGL로 설정한 뒤 Iris 셰이더 팩 목록에서 선택 |
| [Vanilla128 PBR full-v3](https://github.com/10kseason/Atelier-Shaders/releases/download/Stable1.5.1/Vanilla128-PBR-full-v3.zip) (선택) | `resourcepacks` | 설정 → 리소스 팩에서 활성화한 뒤 울트라 셰이더 설정 → 재질 → 텍스처팩 재질 읽기 켜기 |

셰이더를 소스에서 직접 만들려면 `python tools/pack.py`를 실행하고 `dist/`를 확인하세요. Vanilla128 PBR은 릴리스에서 별도로 받습니다.

이전 버전의 확인 환경은 Minecraft 26.4.1, Iris 1.12.5, Sodium 0.9.4입니다. 울트라 1.6.0은 셰이더 컴파일과 OpenGL 모의 장면 검사를 통과했습니다. 실제 게임 내 호환성과 프레임은 아직 확인하지 않았습니다. 설정 메뉴는 한국어와 영어를 지원합니다.

온천 물빛, 도리이 길 안개, 유리 지붕 아래의 눈 막기는 루나의 아틀리에 마을 좌표에 맞춰져 있습니다. 다른 월드에서는 **눈과 물 → 아틀리에 마을 연출**을 끄세요.

## 구조

- `shaders/lib/palette.glsl` · 시간대별 하늘과 빛의 색. 분위기를 바꾸려면 여기부터 봅니다.
- `shaders/lib/sky.glsl` · 오로라, 네모 구름, 별, 해와 달
- `shaders/lib/moments.glsl` · 별똥별, 빗방울 파문, 창문의 물방울과 성에
- `shaders/lib/flakes.glsl` · 가까운 눈송이
- `shaders/lib/light.glsl` · 등불과 표면 밝기
- `ultra/shaders/lib/voxel.glsl` · 블록 격자와 광선 이동
- `ultra/shaders/lib/subcell.glsl` · 부분 블록의 광선 교차 판정
- `ultra/shaders/lib/atmosphere.glsl`, `snow_detail.glsl`, `water_optics.glsl` · 대기 산란, 설면의 요철과 발자국, 물과 얼음의 굴절
- `ultra/shaders/shadowcomp.csh` · 등불 빛 퍼뜨리기
- `ultra/shaders/deferred.fsh` · 간접광 추적과 누적, `deferred1`~`4`는 잡티 제거
- `ultra/shaders/deferred5.fsh`, `deferred6.fsh`, `lib/lunasr.glsl` · 표면 조명과 LunaSR 복원
- `ultra/shaders/shadowcomp_a.csh`~`shadowcomp_l.csh` · 마법·자연 효과, 수면, 풀과 가지, 깃발, 동적 물고임
- `ultra/shaders/lib/solid_fsh.glsl` · LabPBR 재질과 파인 틈
- `ultra/shaders/composite1.fsh`, `composite2.fsh` · 반사 추적과 잡티 제거
- `ultra/shaders/item.properties` · 금속으로 볼 갑옷과 도구 표
- `block.properties` · 블록 종류와 등불 색 표. 새 가구나 등불을 추가하면 여기에 이름을 적습니다.

`python tools/check.py`는 두 팩의 기본·경량·효과 끄기 조합과 울트라 순한맛, 두 맥스 프로필, 사진 찍기, LunaSR 조합을 컴파일합니다. `glslangValidator`가 필요합니다. 실제 화면은 게임에서 확인하세요.

## 한계

- 맥스와 사진 찍기는 카메라 주변 128×64×128 공간에서 부분 블록의 모양을 근사합니다. 복잡한 가구나 얇은 울타리는 실제 모양과 다를 수 있습니다.
- 눈 위의 발자국은 카메라 이동으로 추정하므로 3인칭이나 비행 중에는 어긋날 수 있습니다. 월드에 저장되지 않습니다.
- 멀리 순간이동하면 간접광이 자리 잡는 데 시간이 조금 걸립니다.
- 울트라는 macOS를 지원하지 않습니다. 일반판도 macOS에서는 확인하지 않았습니다.

## 출처

다른 셰이더팩의 코드나 그림은 사용하지 않았습니다. 공개된 짧은 수식의 출처는 각 팩의 `CREDITS.txt`에 있습니다. 개인용 비공식 프로젝트이며 Mojang, Microsoft, Iris 팀과 관련이 없습니다.

## 라이선스

[MIT](LICENSE). 고쳐 쓰고 다시 배포해도 됩니다. 저작권 표시와 라이선스 문구를 함께 넣어 주세요.
