# 루나의 아틀리에 셰이더

설산의 크리스마스 마을을 위해 만든 Minecraft Java용 Iris 셰이더팩입니다. 일반판과 광선 추적을 넣은 울트라, 두 가지가 있습니다.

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

실측 기록은 RTX 4060 Ti, QHD, '맥스' 설정 하나입니다. 울트라 1.3은 프레임 제한 120에서 평균 60프레임을 넘었습니다. 울트라 1.0은 40~50프레임이었습니다. 화면에 무엇이 있는지에 따라 크게 달라집니다. 다른 그래픽카드의 결과는 확인하지 않았습니다.

### LabPBR 텍스처팩

울트라는 [LabPBR](https://shaderlabs.org/wiki/LabPBR_Material_Standard) 텍스처팩의 재질 정보를 읽습니다. [SPBR](https://modrinth.com/resourcepack/spbr) 23.1로 확인했습니다. 재질 정보가 없는 블록은 그림의 명암으로 요철을 만듭니다. 1.2부터 몹, 갑옷, 손에 든 아이템의 재질도 읽습니다. 텍스처팩이 없어도 철, 금, 구리, 다이아몬드, 네더라이트 장비에는 주변이 비칩니다.

## 설치

1. `python tools/pack.py`를 실행해 `dist/`에 zip을 만듭니다.
2. zip을 풀지 말고 게임 폴더의 `shaderpacks`에 넣습니다.
3. 비디오 설정에서 그래픽 API를 OpenGL로 바꿉니다. Iris는 Vulkan에서 동작하지 않습니다.
4. 셰이더 팩 목록에서 골라 적용합니다.

Minecraft 26.4.1, Iris 1.12.5, Sodium 0.9.4에서 확인했습니다. 설정 메뉴는 한국어와 영어를 지원합니다.

온천 물빛, 도리이 길 안개, 유리 지붕 아래의 눈 막기는 루나의 아틀리에 마을 좌표에 맞춰져 있습니다. 다른 월드에서는 **눈과 물 → 아틀리에 마을 연출**을 끄세요.

## 구조

- `shaders/lib/palette.glsl` · 시간대별 하늘과 빛의 색. 분위기를 바꾸려면 여기부터 봅니다.
- `shaders/lib/sky.glsl` · 오로라, 네모 구름, 별, 해와 달
- `shaders/lib/moments.glsl` · 별똥별, 빗방울 파문, 창문의 물방울과 성에
- `shaders/lib/flakes.glsl` · 가까운 눈송이
- `shaders/lib/light.glsl` · 등불과 표면 밝기
- `ultra/shaders/lib/voxel.glsl` · 블록 격자와 광선 이동
- `ultra/shaders/shadowcomp.csh` · 등불 빛 퍼뜨리기
- `ultra/shaders/deferred.fsh` · 간접광 추적과 누적, `deferred1`~`4`는 잡티 제거
- `ultra/shaders/lib/solid_fsh.glsl` · LabPBR 재질과 파인 틈
- `ultra/shaders/composite1.fsh`, `composite2.fsh` · 반사 추적과 잡티 제거
- `ultra/shaders/item.properties` · 금속으로 볼 갑옷과 도구 표
- `block.properties` · 블록 종류와 등불 색 표. 새 가구나 등불을 추가하면 여기에 이름을 적습니다.

`python tools/check.py`는 모든 프로그램을 세 가지 옵션 조합으로 컴파일해 봅니다. `glslangValidator`가 필요합니다. 실제 화면은 게임에서 확인하세요.

## 한계

- 울트라의 광선은 꽉 찬 블록만 벽으로 봅니다. 계단, 반 블록, 가구의 그늘은 화면에 보이는 모양으로 계산합니다.
- 멀리 순간이동하면 간접광이 자리 잡는 데 시간이 조금 걸립니다.
- 울트라는 macOS를 지원하지 않습니다. 일반판도 macOS에서는 확인하지 않았습니다.

## 출처

다른 셰이더팩의 코드나 그림은 사용하지 않았습니다. 공개된 짧은 수식의 출처는 각 팩의 `CREDITS.txt`에 있습니다. 개인용 비공식 프로젝트이며 Mojang, Microsoft, Iris 팀과 관련이 없습니다.

## 라이선스

[MIT](LICENSE). 고쳐 쓰고 다시 배포해도 됩니다. 저작권 표시와 라이선스 문구를 함께 넣어 주세요.
