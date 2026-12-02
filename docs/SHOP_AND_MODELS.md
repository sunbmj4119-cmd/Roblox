# 💰 유료 상품 · 🎨 무료 3D 모델 준비하기

## 1. 🎨 무료 3D 모델 9개 (크리에이터 스토어에서 "받기")
게임이 로블록스 서버에서 모델을 불러오려면 **게임 주인 계정의 인벤토리에 그 모델이 있어야** 해요.
아래 링크를 하나씩 열고 **받기(Get)** 를 눌러 주세요. 전부 무료이고, 들어 있는 스크립트는 게임이 자동으로 지워요.

| # | 모델 | 어디에 쓰나 | 링크 |
|---|---|---|---|
| 1 | Low-Poly Fence (Catherine858) | 산적 야영지 울타리 | https://create.roblox.com/store/asset/4845879207 |
| 2 | Low-Poly Firepit (doctorpepper129) | 야영지 모닥불 | https://create.roblox.com/store/asset/10829472497 |
| 3 | Low Poly Camping Tent (KoralCatcher39) | 야영지 텐트 | https://create.roblox.com/store/asset/84393704354370 |
| 4 | ~~Low-Poly Shop/Merchant Tent (TrulyVeto)~~ | 더 이상 안 씀: 상인·제단 노점은 게임 안에서 직접 조립 | https://create.roblox.com/store/asset/9652490137 |
| 5 | Low poly Street Lantern (I4supraa) | 광장 가로등 | https://create.roblox.com/store/asset/8990192177 |
| 6 | Low Poly Well (sweetgun22) | 광장 우물 | https://create.roblox.com/store/asset/4886540151 |
| 7 | Medieval House (detonador665) | 광장 둘레 마을 집 4채 | https://create.roblox.com/store/asset/1486589794 |
| 8 | wagon (smoud2) | 상인 옆 · 야영지 마차 | https://create.roblox.com/store/asset/85080183467284 |
| 9 | Forest Tower (Armeraivis) | 서리 전초기지 망루 | https://create.roblox.com/store/asset/1232603902 |

받은 뒤에는 **서버만 다시 시작**되면 자동으로 바뀌어요 (새 버전을 올릴 필요 없음). 못 불러온 모델은 지금처럼 도형으로 남아요.
제작자 이름은 광장 크레딧 표지판에 자동으로 들어가 있어요.

## 2. 💰 유료 상품 (게임 패스 4개 + 개발자 상품 7개)
랜덤 상품(뽑기)은 하나도 없어요. 모든 상품이 무엇을 주는지 정확히 적혀 있어요.

### 게임 패스 (한 번 사면 영원히)
| 키 | 이름 | 가격 | 효과 |
|---|---|---|---|
| VIP | 👑 VIP | 299 R$ | 채집량 +25%, 경험치 +10%, 채팅 [VIP] |
| FastFactory | 🏭 쾌속 공장 | 249 R$ | 모든 기계·주민 2배 속도 |
| NightShift | ⏰ 야간 근무 | 149 R$ | 접속 안 해도 기계가 최대 8시간 일함 (원래 1시간) |
| SwiftBoots | 👟 질풍 장화 | 99 R$ | 이동 속도 +4 |

### 개발자 상품 (살 때마다)
| 키 | 이름 | 가격 | 효과 |
|---|---|---|---|
| BuilderCrate | 🌲 건축 상자 | 49 R$ | 나무 300 + 돌 300 (레벨마다 +10%) |
| IronCrate | ⛓️ 철 상자 | 99 R$ | 철 150 + 철 주괴 20 (레벨마다 +10%) |
| GoldCrate | 🟨 금 상자 | 149 R$ | 금 80 + 금괴 10 (레벨마다 +10%) |
| DiamondCrate | 💎 다이아 상자 | 249 R$ | 다이아 15 (레벨마다 +10%) |
| InstantRepair | 🔨 즉시 수리 | 25 R$ | 집 전체 무료 수리 |
| HeartShield | 🛡️ 심장 보호막 | 59 R$ | 90초 동안 심장 불꽃 무적 |
| OvertimeShift | ⏩ 초과 근무 | 79 R$ | 모든 기계·주민이 30분치 생산을 즉시 |

### 로블록스에 등록하는 방법 (둘 중 하나)
**방법 A — 제가 자동으로 만들기 (추천)**
1. Creator Hub → **Open Cloud → API Keys** → 지금 쓰는 키를 열기
2. **Access Permissions** 에서 **Game Passes** 와 **Developer Products** 를 추가하고, 이 게임에 **읽기 + 쓰기** 권한 주기 → 저장
3. 저에게 "권한 추가했어"라고 말해 주세요 → 11개를 만들고 ID를 게임에 넣어서 올릴게요.

**방법 B — 직접 만들기**
1. Creator Hub → 게임 → **Monetization → Passes** 에서 위 패스 4개 생성 (이름·가격·설명은 표 그대로, 아이콘 이미지는 자유)
2. **Monetization → Developer Products** 에서 위 상품 7개 생성
3. 생성된 숫자 ID 11개를 저에게 보내 주세요 → `Config.GamePasses / Config.Products` 의 `Id` 에 넣어서 올릴게요.

ID가 들어가기 전까지는: 게임 주인(오너 테스트 모드)은 상점에서 **무료로 시험 구매**할 수 있고, 다른 사람에게는 "곧 나와요"로 보여요.
