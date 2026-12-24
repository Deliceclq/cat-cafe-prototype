# 猫咖与猫舍模块拆分

当前原型的主要逻辑集中在 `index.html` 的内嵌脚本中。两人并行开发时，不建议继续共同编辑这一个文件。下面的拆分以现有功能为基础，先固定模块边界，再逐步把脚本迁移到独立文件。

## 一、两位开发者的负责范围

| 负责人 | 模块 | 允许直接修改的目录 | 主要功能 |
| --- | --- | --- | --- |
| 开发者 A | 猫咖 | `src/cafe/`、猫咖样式文件 | 营业位、上岗猫选择、猫咖扩张、金币速率、收益结算和收取、猫咖用品 |
| 开发者 B | 猫舍 | `src/kennel/`、猫舍样式文件 | 猫咪照护、布局家具、猫粮和玩具、繁育、派遣、治疗室、店员、任务、宠物市场、图鉴、事件处理 |
| 共同维护 | 公共层 | `src/shared/` | 状态模型、存档、版本清缓存、时间推进、猫咪基础数据、目录配置、格式化、通知和公共 UI 工具 |
| 指定一人维护 | 应用外壳 | `src/app/`、`index.html` | 页面挂载、模块初始化、公共事件转发、发布构建。另一人不要直接改入口文件 |

公共层需要指定一位维护者作为 owner。另一位开发者如果需要公共层能力，先通过接口或数据字段申请，不要在自己的分支里复制一份状态逻辑。

## 二、建议目录

```text
index.html                 # 只保留页面骨架和挂载点
src/
  app/
    bootstrap.js           # 初始化 store、注册模块、启动渲染
    app-shell.js           # 顶层布局和模块间事件转发
  shared/
    constants.js           # APP_VERSION、存档 key、时间常量
    catalogs.js            # 猫粮、玩具、家具、品质、繁育用品目录
    state.js               # 默认状态、状态迁移、字段校验
    store.js               # getState、update、subscribe、save
    storage.js             # 登录、账号存档、版本号和缓存清理
    clock.js               # advanceHours、离线时间、定时器
    cat-rules.js           # 猫咪状态、锁定原因、状态合法性
    economy.js             # 金币、声望、库存的统一加减接口
    events.js              # 公共事件总线和日志接口
    format.js              # 金币、时间、进度条和文本格式化
    security.js            # 猫咪名字过滤和输入校验
    ui.js                  # toast、modal、通用卡片和按钮工具
  cafe/
    cafe-state.js          # 猫咖字段的默认值和迁移
    cafe-service.js        # 营业位、上岗、扩张、收益结算
    cafe-view.js           # 猫咖场景、营业位和收益面板
    cafe-controller.js     # 猫咖按钮和选择列表事件
  kennel/
    kennel-state.js        # 猫舍字段的默认值和迁移
    kennel-layout.js       # 网格、家具摆放、升级和猫舍扩建
    cat-care.js            # 喂食、陪玩、卫生和状态变化
    breeding.js            # 父母选择、繁育锁定、完成、取消和加速
    dispatch.js            # 三条派遣线及其奖励
    treatment.js           # 生病、治疗室和死亡判定
    staff.js               # 店员招聘、工作和工资
    tasks.js               # 每日和每周任务
    market.js              # 宠物市场和流浪猫
    encyclopedia.js        # 猫图鉴解锁和展示
    random-events.js       # 事件列表、选择、展会派遣和奖励
    kennel-view.js         # 猫舍区域视图
    kennel-controller.js   # 猫舍区域事件
  styles/
    shared.css
    cafe.css
    kennel.css
```

如果暂时还不能引入构建工具，可以先按上述边界拆成多个普通脚本，并在 `index.html` 中按 `shared → cafe/kennel → app` 的顺序加载。每个脚本只暴露一个模块对象，避免继续增加全局函数。

## 三、公共状态契约

公共层只负责存取和校验状态，不负责决定某个页面怎么显示。两个业务模块通过 `store` 读写自己的命名空间。

```js
{
  version: '0.9.0',
  session: { account: '', authenticated: false },
  economy: { coins: 1200, reputation: 0 },
  clock: { day: 1, hours: 0, lastOnlineAt: 0 },
  cats: [],
  inventory: {
    food: { economy: 6, standard: 6, premium: 2 },
    breeding: { nutrition: 0, essence: 0 },
    toys: {}
  },
  cafe: {
    level: 1,
    slots: [],
    pendingCoins: 0,
    lastCollectedAt: 0,
    layout: {
      version: 2,
      nextId: 5,
      items: [
        { id: 'starter-tower', type: 'cafeTower', x: 690, y: 330, rotation: 0 }
      ]
    }
  },
  kennel: {
    roomLevel: 1,
    roomHygiene: 84,
    layout: {},
    facilityLevels: {},
    breedingPlan: null,
    dispatch: { lines: [] },
    treatmentRoom: { capacity: 3, treatments: [] },
    staff: {},
    tasks: { daily: {}, weekly: {} },
    market: {},
    encyclopedia: {},
    events: [],
    logs: []
  }
}
```

迁移期间可以继续兼容旧的扁平字段。新代码不要再把猫咖字段和猫舍字段写到对方命名空间中。

当前已接入的猫咖布局仍通过扁平字段 `state.cafeLayout` 保存，数据结构为上述 `layout`，由 `src/cafe/cafe-layout.js` 统一定义和迁移。旧的 `{ 格子编号: 家具类型 }` 存档会转换为独立实例。只有创建默认存档、载入迁移和保存猫咖布局时写入该字段；编辑中的改动只写临时方案。库存沿用共享 `furnitureInventory`，新增猫咖用品类型为 `cafeTower`、`cafeBed`、`cafeWindow` 和 `cafePlant`。

家具占地与互动点定义在猫咖目录中，位置和旋转由实例保存；窗台属于墙面家具。地图尺寸从猫咖等级计算，扩张不重排旧实例。镜头平移和缩放是临时视图状态，不写入经营存档。经营收益继续使用共享时钟，场景动画只负责表现。

## 四、模块之间只通过这些接口通信

### 公共层提供

```js
store.getState()
store.patch(path, value)
store.subscribe(listener)
store.save()
clock.advance(hours)
economy.addCoins(amount, reason)
economy.spendCoins(amount, reason)
catRules.canUse(catId, action)
events.emit(type, payload)
events.on(type, handler)
ui.openModal(viewModel)
ui.toast(message)
```

### 猫咖提供

```js
cafe.getRate()
cafe.getSlots()
cafe.assignCat(catId)
cafe.removeCat(catId)
cafe.expand()
cafe.collect()
cafe.render(root)
```

### 猫舍提供

```js
kennel.getCat(id)
kennel.getAvailableCats(action)
kennel.onTimeAdvanced(hours)
kennel.render(root)
```

猫舍不能直接修改 `cafe.pendingCoins`，猫咖也不能直接修改繁育、治疗或派遣字段。跨模块行为通过事件完成。

## 五、跨模块事件约定

事件名称统一使用 `领域:动作` 格式。

| 事件 | 发送方 | 订阅方 | 数据 |
| --- | --- | --- | --- |
| `clock:advanced` | 公共时钟 | 猫咖、猫舍 | `{ hours, source }` |
| `cat:status-changed` | 猫舍 | 猫咖 | `{ catId, status }` |
| `cat:removed` | 猫舍 | 猫咖、公共层 | `{ catId, reason }` |
| `cat:available-changed` | 猫舍 | 猫咖 | `{ catId }` |
| `cafe:income-collected` | 猫咖 | 猫舍任务、公共层 | `{ amount }` |
| `breeding:completed` | 猫舍 | 图鉴、任务、日志 | `{ kittenId, parentIds }` |
| `market:cat-added` | 猫舍 | 图鉴、任务 | `{ catId, source }` |
| `event:resolved` | 猫舍 | 任务、日志 | `{ eventId, choice }` |

例如时间推进时，公共层只推进统一时钟并发出 `clock:advanced`。猫咖据此结算收益，猫舍据此消耗饱腹、推进繁育和治疗、刷新任务，不要让两个模块各自维护一套时间。

## 六、现有单文件代码的迁移对应关系

### 公共层

- `APP_VERSION`、版本缓存清理、`STORAGE_KEY` 等 → `shared/constants.js`、`shared/storage.js`
- `createDefaultState`、`hydrateAccountState`、`saveState`、`loadState`、登录注册 → `shared/state.js`、`shared/storage.js`
- `clamp`、`money`、`randomItem`、名字屏蔽 → `shared/format.js`、`shared/security.js`
- `advanceHours` 的统一时间入口和 `setInterval` → `shared/clock.js`
- `furnitureCatalog`、`foodCatalog`、`qualityCatalog`、`toyCatalog`、`breedingCatalog` → `shared/catalogs.js`

### 猫咖

- `getCafeSlots`、`getCafeExpansionCost`
- `cafeCats`、`cafeRate`、`settleCafeIncome`、`collectCafeIncome`
- `renderCafe`、`toggleCafe`、`expandCafe`
- 猫咖选择器中与上岗相关的筛选和不可上岗理由

### 猫舍

- 布局和家具：`getGridSize`、`getFacilityLevel`、`getFacilityPower`、`onCellClick`、`renderKennel`、`renderFurniture`
- 照护：`feedAll`、`feedOne`、`playWithAll`、`playOne`、`cleanRoom`、猫咪详情页
- 繁育：`renderParents`、`breed`、`cancelBreed`、`useBreedingItem`
- 派遣：`renderDispatch`、`startDispatch`、`advanceDispatch`、`claimDispatch`
- 治疗和店员：`sendCatToTreatment`、`advanceTreatments`、`markCatSick`、`renderTreatmentRoom`、`hireStaff`
- 任务、市场、图鉴和事件：对应的 `render*`、`ensure*`、`claim*`、`resolve*` 函数

## 七、避免冲突的开发规则

1. **不要把业务逻辑写回 `index.html`。** 入口只负责挂载和加载模块。
2. **每个功能只拥有一个状态写入者。** 例如 `cafe.pendingCoins` 只能由猫咖服务写入。
3. **公共状态字段先登记再使用。** 在 `state.js` 增加字段后，附带默认值、迁移逻辑和类型说明。
4. **跨模块需求先定义事件。** 不直接引用对方模块的局部变量或 DOM 节点。
5. **视图和逻辑分开。** `render` 只读状态并绑定事件，金币、库存和猫咪状态变化必须进入 service。
6. **一个功能一个提交。** 提交信息带模块前缀，例如 `cafe: add manual cat assignment`、`kennel: add treatment queue`、`shared: migrate state schema`。
7. **合并顺序固定。** 先合并 `shared` 契约，再合并猫咖或猫舍实现，最后由应用外壳 owner 接入入口。

## 八、推荐实施顺序

1. 先冻结当前 `index.html` 作为可运行基线，创建 `src/shared` 和 `src/app`。
2. 由公共层 owner 抽出目录配置、默认状态、存档和统一时间入口，行为保持不变。
3. 开发者 A 抽出猫咖服务和视图，开发者 B 抽出猫舍服务和视图。两人只改各自目录。
4. 用 `app-shell` 连接两个模块，逐项替换旧的内嵌函数。
5. 每次迁移后用同一份手动检查表验证登录、离线收益、繁育、治疗和事件存档。
6. 最后删除旧的内嵌逻辑，并递增 `APP_VERSION`，在 `README.md` 记录更新内容。

