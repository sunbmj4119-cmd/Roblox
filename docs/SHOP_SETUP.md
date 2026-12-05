# 💰 유료 상품 등록 방법

> ✅ **2026-12-05 등록 완료.** API 키 권한 추가 후 Open Cloud로 12개를 모두 만들었고(이미지 포함), 번호는 `src/shared/Config.luau`에 들어가 있습니다.
>
> | 키 | 번호 | 가격 |
> |---|---|---|
> | VIP (패스) | 2111151735 | 299 |
> | FastFactory (패스) | 2111089777 | 249 |
> | NightShift (패스) | 2108952971 | 149 |
> | SwiftBoots (패스) | 2111419780 | 99 |
> | StarterPack | 3739978260 | 99 |
> | BuilderCrate | 3739978341 | 49 |
> | IronCrate | 3739978361 | 99 |
> | GoldCrate | 3739978384 | 149 |
> | DiamondCrate | 3739978402 | 249 |
> | InstantRepair | 3739978417 | 25 |
> | HeartShield | 3739978434 | 59 |
> | OvertimeShift | 3739978456 | 79 |
>
> 가격·설명·이미지는 Creator Hub → Monetization에서 언제든 바꿀 수 있습니다(게임 안 가격은 Roblox 가격을 그대로 읽습니다).

지금 게임 안의 상점은 다 만들어져 있습니다. 상품 번호(Id)만 0으로 비어 있어서, 주인 계정 말고는 "곧 출시"로 보입니다. 아래 둘 중 하나만 하면 됩니다.

---

## 방법 A. 직접 만들고 번호만 알려주기 (추천)

### 1) 게임 패스 4개 만들기 (한 번 사면 영구)

1. [create.roblox.com](https://create.roblox.com) 로그인 → **Creations(내 작품)** → **Night Raid Survival** 선택
2. 왼쪽 메뉴 **Monetization(수익 창출)** → **Passes(패스)** → **Create a Pass(패스 만들기)**
3. 이미지를 올리고(아래 표의 파일), 이름과 설명을 붙여넣고 **Create Pass**
4. 만든 패스를 눌러 **Sales(판매)** 탭 → **Item for Sale(판매 중)** 켜기 → 가격 입력 → **Save**
5. 패스 주소의 숫자가 패스 번호입니다(예: `.../passes/123456789/...`). 이 번호를 복사해 두세요.

| 키 | 이름 | 가격 | 설명 (붙여넣기) | 이미지 |
|---|---|---|---|---|
| VIP | VIP | 299 | +25% gathering • +10% bonus XP • a [VIP] chat tag / 채집 +25%, 경험치 +10%, VIP 표시 | `assets/shop/pass_VIP.png` |
| FastFactory | Fast Factory | 249 | All your machines and villagers work twice as fast / 기계와 주민이 2배 빠르게 일해요 | `assets/shop/pass_FastFactory.png` |
| NightShift | Night Shift | 149 | Machines keep working up to 8 hours while you're away / 접속하지 않아도 기계가 8시간 일해요 | `assets/shop/pass_NightShift.png` |
| SwiftBoots | Swift Boots | 99 | +4 move speed, forever / 이동 속도 +4 (영구) | `assets/shop/pass_SwiftBoots.png` |

### 2) 개발자 상품 8개 만들기 (여러 번 살 수 있음)

1. 같은 **Monetization** 메뉴 → **Developer Products(개발자 상품)** → **Create a Developer Product**
2. 이름, 설명, 가격, 이미지를 넣고 **Create** (또는 **Save**)
3. 목록에 보이는 **Product ID(상품 번호)**를 복사해 두세요.

| 키 | 이름 | 가격 | 설명 (붙여넣기) | 이미지 |
|---|---|---|---|---|
| StarterPack | Starter Pack | 99 | One time only! 1500 wood, 1500 stone, 300 iron, 30 gold, 20 leather, 15 cooked meat / 단 한 번! 시작 패키지 | `product_StarterPack.png` |
| BuilderCrate | Builder Crate | 49 | Wood and stone (more at higher levels) / 나무·돌 상자 (레벨이 높을수록 더 많이) | `product_BuilderCrate.png` |
| IronCrate | Iron Crate | 99 | Iron and iron bars (more at higher levels) / 철·철괴 상자 | `product_IronCrate.png` |
| GoldCrate | Gold Crate | 149 | Gold and gold bars (more at higher levels) / 금·금괴 상자 | `product_GoldCrate.png` |
| DiamondCrate | Diamond Crate | 249 | Diamonds (more at higher levels) / 다이아 상자 | `product_DiamondCrate.png` |
| InstantRepair | Instant Repair | 25 | Fixes everything at home for free / 집의 모든 것을 즉시 수리 | `product_InstantRepair.png` |
| HeartShield | Heart Shield | 59 | Your heart fire can't be hurt for 90 seconds / 90초 동안 심장불 무적 | `product_HeartShield.png` |
| OvertimeShift | Overtime Shift | 79 | Every machine and villager instantly makes 30 minutes of goods / 기계·주민이 30분치 물건을 즉시 생산 | `product_OvertimeShift.png` |

이미지 12개는 모두 `assets/shop/` 폴더에 있습니다(512×512 PNG). 패스 이미지는 동그랗게 잘려 보이도록 가운데에 그려 두었습니다.

### 3) 번호를 알려주세요

아래처럼 보내 주시면 Config에 넣고, 테스트 후 출시까지 해 드립니다.

```
VIP = 123456789
FastFactory = ...
NightShift = ...
SwiftBoots = ...
StarterPack = ...
BuilderCrate = ...
IronCrate = ...
GoldCrate = ...
DiamondCrate = ...
InstantRepair = ...
HeartShield = ...
OvertimeShift = ...
```

---

## 방법 B. API 키 권한 추가 (제가 12개를 한 번에 만듦)

예전에 상품 만들기를 시도했을 때 지금 쓰는 API 키에 권한이 없어 거절되었습니다("Scope not authorized").

1. [create.roblox.com](https://create.roblox.com) → 오른쪽 위 계정 메뉴 또는 대시보드의 **Open Cloud** → **API Keys**
2. 지금 쓰는 키(장소 게시용 키)를 찾아 **Edit(편집)**
3. **Access Permissions(접근 권한)** → **Select API System**에서 아래 두 개를 추가합니다.
   - **game-pass** (게임 패스): Read + Write
   - **developer-product** (개발자 상품): Read + Write
4. 각각 대상 게임으로 **Night Raid Survival**을 고르고 **Save**
5. 저에게 "권한 추가했어"라고만 알려주세요. 키 값 자체는 절대 채팅에 붙여넣지 마세요. 키는 이미 안전한 곳에 저장되어 있습니다.

그러면 제가 위 표대로 패스 4개와 상품 8개를 만들고, 이미지는 직접 올려달라고 안내드리거나(이미지 업로드는 별도 권한) Config에 번호를 넣어 출시합니다.

---

## 등록 후 확인할 것

- 게임 안 🛒 상점에서 가격이 "곧 출시"가 아닌 **R$ 숫자**로 보이는지 확인
- 주인 계정이 아닌 다른 계정(또는 친구)으로 들어가 구매 창이 뜨는지 확인
- **정식 공개 전에 `Config.OwnerTestMode`를 꺼야 합니다.** 켜져 있으면 주인 계정에서 상품이 무료 테스트로 처리됩니다.

참고 문서:
- [Roblox Creator Hub - Passes](https://create.roblox.com/docs/production/monetization/passes)
- [Open Cloud - API 키 관리](https://create.roblox.com/docs/cloud/auth/api-keys)
- [Open Cloud - 게임 패스 API](https://create.roblox.com/docs/cloud/reference/features/game-passes)
