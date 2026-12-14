# AGENTS.md

## 多租户数据隔离实现

项目采用 MyBatis Plus 租户拦截器 + ThreadLocal 上下文的方式实现多租户数据隔离。

### 核心实现

#### 1. 租户上下文获取
- `TenantContextWebFilter`: 从 HTTP Header `tenant-id` 中读取租户 ID
- `TenantContextHolder`: 使用 `TransmittableThreadLocal` 存储当前请求的租户 ID

位置: `yudao-framework/yudao-spring-boot-starter-biz-tenant/src/main/java/cn/iocoder/yudao/framework/tenant/core/`

#### 2. 数据库层隔离
- `TenantDatabaseInterceptor`: 实现 MyBatis Plus 的 `TenantLineHandler` 接口
- 自动在所有 SQL 的 WHERE 条件中注入 `tenant_id = ?`
- 只对继承 `TenantBaseDO` 的表自动添加租户条件

#### 3. 实体基类
```java
// TenantBaseDO.java
public abstract class TenantBaseDO extends BaseDO {
    private Long tenantId;  // 多租户编号
}
```
所有需要多租户隔离的实体类继承此类即可自动获得隔离能力。

#### 4. 系统租户管理
- `TenantDO`: 租户实体，包含名称、套餐、过期时间等
- `TenantPackageDO`: 租户套餐，控制每个租户的菜单权限

#### 5. 其他层面隔离
框架还实现了：
- Redis 缓存隔离 (`TenantRedisCacheManager`)
- MQ 消息隔离 (RabbitMQ/RocketMQ)
- 定时任务隔离 (`TenantJobAspect`)

### 总结
通过在 SQL 层面自动注入 `tenant_id` 条件，实现**行级数据隔离**。这是目前较主流的 SaaS 多租户方案，性能开销小、对业务代码透明。

---

## yudao-module-system 业务模块

基于 **芋道(Yudao) SaaS 框架** 的二次开发项目。

### 框架原生模块（标准功能）

| 模块 | 功能 |
|------|------|
| auth | 登录认证 |
| permission | 菜单、角色、权限 |
| user | 用户管理 |
| dept | 部门管理 |
| tenant | 租户管理 |
| dict | 字典管理 |
| mail/notify | 消息通知 |
| sms | 短信服务 |
| oauth2 | 第三方登录 |
| logger | 日志记录 |

### 二次开发模块（业务功能）

| 模块 | 功能 |
|------|------|
| scenicSpot | 景点管理 |
| shoppingFacility | 服务设施 |
| shoppingFacilApp | 服务设施H5 |
| amusementProgram | 游乐项目 |
| amusementRides | 游乐项目H5 |
| agentBackend | 演出节目时间管理 |
| commentManagement | 评论管理 |
| scenicSpotCoordinate | 景点坐标配置 |
| performanceProgram | 演出节目 |
| nearbyPerformances | 在他附近 |
| file | 文件管理 |
| travelRouteManagement | 线路推荐管理 |
| userAction | 用户行为（打卡/第三方登录） |
| pointSearch | 全点位搜索H5（跨表搜索景点/游乐/服务/演出设施，按租户策略聚合，Redis懒加载+分布式锁） |
| track | 访问埋点（H5首页访问上报 + B端流水/统计） |
| checkinRecommend | 打卡推荐（V2 表，单条记录存景点ID列表） |
| announcement | 公告管理 |
| sightseeing | 观光车路线/车辆管理 |
| beidou | 北斗车联网（车辆定位/轨迹/报警） |
| handDrawnPath | 手绘地图路网导航（Dijkstra） |
| translate | 翻译代理（千问 LLM，Redis缓存） |
| operationInfo | 运营信息（营业时间/运营活动/法定节假日，V35；App月聚合+Redis月缓存+节假日同步Job） |
| themeActivity | 主题活动（关联游乐项目，三开关+坐标双表联动，V36；SJZC点位搜索接入） |
| cateringProgram | 餐饮管理B端（V26/V28/V32/V33，镜像游乐结构+菜品商品表） |
| cateringRides | 餐饮H5（列表/详情，距离排序，同款amusementRides风格） |
| shopManage | 商店管理B端（独立建表V30/V31，与购物设施/自营商店完全隔离） |
| shopManageApp | 商店H5（列表/详情） |
| shopGoods | 购物设施商品（service层，V29 shop_goods表） |
| promo | 优惠券/购票套餐（绑定关系落库V27+三方明细存Redis不落库+PromoGateway） |
| shortCode | 短码跳转（公开 /app-api/s/{code} 302 纯跳转；PG 权威存储 + Redis 无 TTL 读缓存 + 空值占位防穿透 + 启动预热；全局表，唯一例外继承 BaseDO 而非 TenantBaseDO） |

### 代码结构规范

每个模块遵循标准的 MVC 结构：`controller` → `service` → `mapper` → `DO`，并继承 `TenantBaseDO` 实现多租户隔离。

代码位置：`yudao-module-system/src/main/java/cn/iocoder/yudao/module/system/`

---

## shoppingFacilApp 模块（服务设施H5）

### 数据结构

复用 `shoppingFacility` 模块的表结构：

| 表名 | 说明 |
|------|------|
| `shopping_facility_basic_info` | 基础信息（名称、坐标、区域、介绍、点击数、评论数） |
| `shopping_facility_detail_info` | 详情信息（开放时间、无障碍设施、游客须知、是否附近显示） |
| `shopping_facility_file_info` | 文件信息（图片、视频、音频） |

### 核心功能

| 接口 | 说明 |
|------|------|
| `ingFacilAppList` | 获取服务设施设施列表（支持分页、排序、距离计算） |
| `getShoppingFacilAppDetail` | 获取服务设施设施详情 |

### 业务特点

- **支持多租户隔离**
- 软删除机制（status/deleted 字段）
- 支持按距离排序
- 支持计算步行时间
- 支持多语言音频（中文/英文）
- 无障碍设施使用 JSON 格式存储
- **文件信息增强**：返回文件信息时包含文件 ID

### VO 字段

**ShoppingFacilAppReqVO**:
- 基础: pageNo, pageSize, scenicType, sortType, lat, lng

**ShoppingFacilAppRespVO**:
- 基础: shoppingId, shoppingName, lat, lng, areaId, areaIdValue, distance, walkTime, smallThumUrl

**ShoppingFacilAppDetailRespVO**:
- 基础: shoppingId, shoppingName, areaId, areaIdValue, isGuideMap, shoppingIntroduction, lat, lng
- 详情: accessibleFacilities, accessibilityCustom, isNearbyDisplay, visitorNotice, openingStartTime, openingEndTime, flowIndex, fireIndex
- 文件: image, video, audioList

### 文件结构

```
yudao-module-system/.../shoppingFacilApp/
├── controller/
│   └── app/
│       └── ShoppingFacilAppController.java
├── service/
│   ├── ShoppingFacilAppService.java
│   └── impl/ShoppingFacilAppServiceImpl.java
└── vo/
    ├── ShoppingFacilAppReqVO.java
    ├── ShoppingFacilAppRespVO.java
    └── ShoppingFacilAppDetailRespVO.java
```

---

## shoppingFacility 模块（服务设施设施管理）

### 数据结构

共 **3 张表**：

| 表名 | 说明 |
|------|------|
| `shopping_facility_basic_info` | 基础信息（名称、坐标、区域、介绍、点击数、评论数） |
| `shopping_facility_detail_info` | 详情信息（开放时间、无障碍设施、游客须知、是否附近显示） |
| `shopping_facility_file_info` | 文件信息（图片、视频、音频） |

### 核心功能

| 接口 | 说明 |
|------|------|
| `addShoppingFacility` | 新增服务设施 |
| `updateShoppingFacility` | 修改服务设施 |
| `deleteShoppingFacility` | 删除服务设施（软删） |
| `queryShoppingFacility` | 查询详情 |
| `getShoppingFacilityBasicInfo` | 分页查询列表 |
| `fileUpload` | OSS 文件上传 |
| `downloadFile` | 文件下载 |
| `deleteUploadFile` | 删除文件 |
| `batchImportFromZip` | 从 ZIP 包批量导入（解析 Excel + 媒体文件） |
| `exportShoppingFacilityDetailInfo` | 导出为 ZIP 包（Excel + 图片/视频/音频） |
| `incrementReviewsNumber` | 增加评论数 |
| `incrementClickNumber` | 增加点击数 |

### 业务特点

- **支持多租户隔离**（已完成改造）
- 软删除机制（status/deleted 字段）
- 5 位数随机 ID 作为 shoppingId
- 支持多语言音频（中文/英文）
- 无障碍设施使用 JSON 格式存储
- **数据安全**：使用 BaseDO.clean() 方法防止前端直接修改 creator/updater 字段
- **文件信息增强**：返回文件信息时包含文件 ID

### VO 字段

**ShoppingFacilityOpReqVO**:
- 基础: shoppingId, shoppingName, longitude, latitude, areaId, isGuideMap, shoppingIntroduction
- 详情: openingStartTime, openingEndTime, accessibleFacilities, accessibilityCustom, visitorNotice, isNearbyDisplay
- 文件: imageFileUrl, videoFileUrl, audioFileChineseUrl, audioFileEnglishUrl

### 文件结构

```
yudao-module-system/.../shoppingFacility/
├── controller/
│   └── ShoppingFacilityController.java
├── service/
│   ├── ShoppingFacilityService.java
│   └── impl/ShoppingFacilityServiceImpl.java
├── dal/
│   ├── dataobject/
│   │   ├── ShoppingFacilityBasicInfo.java
│   │   ├── ShoppingFacilityDetailInfo.java
│   │   └── ShoppingFacilityFileInfo.java
│   └── mysql/
│       ├── ShoppingFacilityBasicInfoMapper.java
│       ├── ShoppingFacilityDetailInfoMapper.java
│       └── ShoppingFacilityFileInfoMapper.java
└── vo/
    ├── ShoppingFacilityOpReqVO.java
    ├── ShoppingFacilityOpRespVO.java
    ├── ShoppingIdFacilityReqVO.java
    └── ShoppingFacilityExportReqVO.java
```

---

## scenicSpot 模块（景点管理）

### 数据结构

共 **3 张表**：

| 表名 | 说明 |
|------|------|
| `scenic_spot_base_info` | 基础信息（名称、坐标、区域、介绍、点击数、评论数） |
| `scenic_spot_detail_info` | 详情信息（基础信息 JSON、无障碍设施、游客须知、是否附近显示） |
| `scenic_spot_file_info` | 文件信息（图片、视频、音频、讲解词） |

### 核心功能

- 新增景点
- 修改景点
- 删除景点（软删）
- 查询景点详情
- 分页查询景点列表
- 文件上传/下载/删除
- 批量导入/导出

### 业务特点

- **支持多租户隔离**
- 软删除机制（status/deleted 字段）
- 景点基础信息使用 JSONB 格式存储
- 支持多语言音频（中文/英文）
- 无障碍设施使用逗号分隔存储
- **数据安全**：使用 BaseDO.clean() 方法防止前端直接修改 creator/updater 字段
- **文件信息增强**：返回文件信息时包含文件 ID

### VO 字段

**ScenicSpotOpReqVO**:
- 基础: spotId, spotName, longitude, latitude, areaId, isGuideMap, spotIntroduction
- 详情: spotBaseInfo, accessibility, accessibilityCustom, visitorNotice, isNearbyDisplay
- 文件: imageFileUrl, videoFileUrl, audioFileChineseUrl, audioFileEnglishUrl, explanationScriptFileUrl

### 文件结构

```
yudao-module-system/.../scenicSpot/
├── controller/
│   └── ScenicSpotController.java
├── service/
│   ├── ScenicSpotService.java
│   └── impl/ScenicSpotServiceImpl.java
├── dal/
│   ├── dataobject/
│   │   ├── ScenicSpotBaseInfo.java
│   │   ├── ScenicSpotDetailInfo.java
│   │   └── ScenicSpotFileInfo.java
│   └── mysql/
│       ├── ScenicSpotBaseInfoMapper.java
│       ├── ScenicSpotDetailInfoMapper.java
│       └── ScenicSpotFileInfoMapper.java
└── vo/
    ├── ScenicSpotOpReqVO.java
    └── ScenicSpotOpRespVo.java
```

---

## CommentManagement 模块（评论管理）

### 数据结构

- 使用 `user_performance_review` 表存储评论数据

### 核心功能

- 评论列表查询
- 评论详情查看
- 评论审核
- 批量审核
- 评论统计

### 业务特点

- **支持多租户隔离**
- 软删除机制
- 评论状态管理（待审核、正常展示、违规屏蔽）
- 支持按演出节目、用户等维度查询

### VO 字段

**CommentManagementDataRespVO**: 评论管理数据响应
**DetailedCommentListReqVO**: 详细评论列表请求
**DetailedCommentListRespVO**: 详细评论列表响应
**BatchAuditReqVO**: 批量审核请求
**PerformanceReviewStatisticsRespVO**: 评论统计响应

### 文件结构

```
yudao-module-system/.../commentManagement/
├── controller/
│   └── CommentManagementController.java
├── service/
│   ├── CommentManagementService.java
│   └── impl/CommentManagementServiceImpl.java
├── dal/
│   ├── dataobject/
│   │   └── UserPerformanceReview.java
│   └── mysql/
│       └── UserPerformanceReviewMapper.java
└── vo/
    ├── BatchAuditReqVO.java
    ├── CommentManagementDataRespVO.java
    ├── CommentManagementExportReqVO.java
    ├── DetailedCommentListReqVO.java
    ├── DetailedCommentListRespVO.java
    └── PerformanceReviewStatisticsRespVO.java
```

---

## userAction 模块（用户行为）

### 接口概览

提供 App 端（H5/小程序）用户行为相关的公开接口，全部标记 `@PermitAll` 和 `@TenantIgnore`。

| 接口 | 方法 | 路径 | 说明 |
|------|------|------|------|
| 打卡 | `POST` | `/system/userAction/userCheckin` | 用户打卡 + 评价 |
| 评价分页 | `GET` | `/system/userAction/getUserCommentPage` | 获取审核通过的评价列表 |
| 增加点击数 | `GET` | `/system/userAction/incrementClickNumber` | 按关联类型增加点击计数 |
| 租户名查ID | `GET` | `/system/userAction/get-id-by-name` | 根据租户名获取租户编号 |
| 第三方登录 | `POST` | `/system/userAction/login/third-party` | 第三方 OAuth 登录获取用户信息 |

### 核心功能

- **打卡（userCheckin）**：用户对节目/景点/游乐/服务设施进行打卡评价，同时记录到 `user_performance_review` 表并递增对应实体的评论数
- **评价分页（getUserCommentPage）**：按 `relationType` + `relationId` 查询审核通过的公开评价
- **点击数递增（incrementClickNumber）**：`relationType`：1=节目，2=景点，3=游乐，4=服务设施
- **第三方登录（login/third-party）**：通过 authCode 与第三方 OAuth 平台交换 accessToken，再获取用户信息

### 第三方登录流程

```
客户端传入 authCode
    │
    ▼
获取 accessToken（MD5签名 + 时间戳 + nonce 认证）
    │
    ▼
用 accessToken 调用 getUserInfo 接口
    │
    ▼
返回 ResponseUserInfoData（用户信息）
```

认证参数通过字典 `THIRD_PARTY_CONFIG` 配置（appId、appSecret、远程地址等），使用 MD5(timestamp+nonce+appId+appSecret) 作为 authorization 签名。

### VO 字段

**CheckinReqVO**（打卡请求）:
- userId, phoneNumber, relationType, relationId, scenicType, rating, content, tenantId

**ThirdPartyLoginRequestVO**（第三方登录请求）:
- authCode（认证码，必填）

**GetUserInfoResponseEntity.ResponseUserInfoData**（第三方用户信息响应）:

| 字段 | 类型 | 说明 |
|------|------|------|
| merchantId | String | 商户ID |
| accountId | String | 账户ID |
| account | String | 账户 |
| phone | String | 手机号（可能为null） |
| userId | String | 用户ID |
| nickName | String | 昵称（可能为null） |
| realName | String | 真实姓名（可能为null） |
| unionID | String | 微信unionID（未登录时也有值） |
| memberCode | String | 会员编号（登录后有值） |

**GetTokenResponseEntity**（第三方 Token 响应）:
- Data.accessToken（访问令牌）

**LoginResponseVO**（登录响应）:
- accessToken, expiresIn, userInfo（userId、phone、username、email）

### 业务特点

- **无需登录认证**：所有接口标记 `@PermitAll`，App 端公开访问
- **忽略租户隔离**：所有接口标记 `@TenantIgnore`
- 打卡同步写入 `user_performance_review` 表，并自动递增对应实体的评论数
- 第三方登录认证参数从字典 `THIRD_PARTY_CONFIG` 动态读取，支持不同平台切换
- 第三方登录返回的用户信息通过 `GetUserInfoResponseEntity` 反序列化，新增 `unionID` 和 `memberCode` 字段

### 数据模型

| 表名 | 说明 |
|------|------|
| `user_performance_checkin` | 用户打卡记录 |
| `user_performance_review` | 用户评价记录 |

### 文件结构

```
yudao-module-system/.../userAction/
├── controller/
│   └── app/
│       └── userAction/
│           └── UserActionController.java
├── service/
│   ├── UserActionService.java
│   └── impl/
│       └── UserActionServiceImpl.java
├── dal/
│   ├── mysql/
│   │   └── userAction/
│   │       └── UserActionMapper.java
│   └── dataobject/
│       └── sjzc/
│           ├── UserPerformanceCheckin.java
│           └── UserPerformanceReview.java
└── vo/
    ├── CheckinReqVO.java
    ├── CheckinRespVO.java
    ├── GetTokenResponseEntity.java
    ├── GetUserInfoResponseEntity.java
    ├── LoginResponseVO.java
    ├── ThirdPartyLoginRequestVO.java
    └── UserCommentDataRespVO.java
```

### 测试

- `GetUserInfoResponseEntityTest`：验证 `GetUserInfoResponseEntity` 的 JSON 反序列化，覆盖 `unionID`/`memberCode` 有值、无值、仅 unionID 等场景

---

## PerformanceProgram 模块（演出节目管理）

### 数据结构

共 **3 张表**：

| 表名 | 说明 |
|------|------|
| `performance_program_basic_info` | 基础信息（节目ID、名称、类型、介绍、坐标、区域、点击数、评论数） |
| `performance_program_detail_info` | 详情信息（开放时间、无障碍设施、游客须知、是否附近显示） |
| `performance_program_file_info` | 文件信息（图片、视频、音频） |

### 核心功能

- 新增演出节目
- 修改演出节目
- 删除演出节目（软删）
- 查询演出节目详情
- 分页查询演出节目列表
- 文件上传/下载/删除
- 批量导入/导出

### 业务特点

- **支持多租户隔离**
- 软删除机制（status/deleted 字段）
- 5 位数随机 ID 作为 performanceId
- 支持多语言音频（中文/英文）
- 无障碍设施使用 JSON 格式存储
- **数据安全**：使用 BaseDO.clean() 方法防止前端直接修改 creator/updater 字段
- **文件信息增强**：返回文件信息时包含文件 ID
- **非必填字段**：演出介绍、演出节目地点、所属区域、演出时长、适合年龄、游客须知为非必填字段（Excel导入时允许为空）

### VO 字段

**PerformanceProgramOpReqVO**:
- 基础: performanceId, performanceName, programType, performanceIntroduction, longitude, latitude, areaId, performanceLocation, isGuideMap
- 详情: openingStartTime, openingEndTime, accessibleFacilities, accessibilityCustom, visitorNotice, isNearbyDisplay
- 文件: imageFileUrl, videoFileUrl, audioFileChineseUrl, audioFileEnglishUrl

### 文件结构

```
yudao-module-system/.../performanceProgram/
├── controller/
│   └── PerformanceProgramController.java
├── service/
│   ├── PerformanceProgramService.java
│   └── impl/PerformanceProgramServiceImpl.java
├── dal/
│   ├── dataobject/
│   │   ├── PerformanceProgramBasicInfo.java
│   │   ├── PerformanceProgramDetailInfo.java
│   │   └── PerformanceProgramFileInfo.java
│   └── mysql/
│       ├── PerformanceProgramBasicInfoMapper.java
│       ├── PerformanceProgramDetailInfoMapper.java
│       └── PerformanceProgramFileInfoMapper.java
└── vo/
    ├── PerformanceProgramExportReqVO.java
    ├── PerformanceProgramExportVO.java
    ├── PerformanceProgramInfoRespVO.java
    ├── PerformanceProgramOpReqVO.java
    ├── PerformanceProgramOpRespVO.java
    ├── PerformanceProgramReqVO.java
    └── PerformanceProgramRespVO.java
```

---

## amusementProgram 模块（游乐项目管理）

### 数据结构

共 **3 张表**：

| 表名 | 说明 |
|------|------|
| `amusement_program_basic_info` | 基础信息（节目ID、名称、类型、介绍、坐标、区域、点击数、评论数） |
| `amusement_program_detail_info` | 详情信息（开放时间、无障碍设施、游客须知、是否附近显示） |
| `amusement_program_file_info` | 文件信息（图片、视频、音频） |

### 核心功能

- 新增游乐项目
- 修改游乐项目
- 删除游乐项目（软删）
- 查询游乐项目详情
- 分页查询游乐项目列表
- 文件上传/下载/删除
- 批量导入/导出

### 业务特点

- **支持多租户隔离**
- 软删除机制（status/deleted 字段）
- 5 位数随机 ID 作为 amusementId
- 支持多语言音频（中文/英文）
- 无障碍设施使用 JSON 格式存储
- **数据安全**：使用 BaseDO.clean() 方法防止前端直接修改 creator/updater 字段
- **文件信息增强**：返回文件信息时包含文件 ID

### VO 字段

**AmusementProgramOpReqVO**:
- 基础: amusementId, amusementName, programType, amusementIntroduction, longitude, latitude, areaId, amusementLocation, isGuideMap
- 详情: openingStartTime, openingEndTime, accessibleFacilities, accessibilityCustom, visitorNotice, isNearbyDisplay
- 文件: imageFileUrl, videoFileUrl, audioFileChineseUrl, audioFileEnglishUrl

### 文件结构

```
yudao-module-system/.../amusementProgram/
├── controller/
│   └── AmusementProgramController.java
├── service/
│   ├── AmusementProgramService.java
│   └── impl/AmusementProgramServiceImpl.java
├── dal/
│   ├── dataobject/
│   │   ├── AmusementProgramBasicInfo.java
│   │   ├── AmusementProgramDetailInfo.java
│   │   └── AmusementProgramFileInfo.java
│   └── mysql/
│       ├── AmusementProgramBasicInfoMapper.java
│       ├── AmusementProgramDetailInfoMapper.java
│       └── AmusementProgramFileInfoMapper.java
└── vo/
    ├── AmusementIdProgramReqVO.java
    ├── AmusementProgramExportReqVO.java
    ├── AmusementProgramOpReqVO.java
    └── AmusementProgramOpRespVO.java
```

---

## amusementRides 模块（游乐项目H5）

### 数据结构

复用 `amusementProgram` 模块的表结构：

| 表名 | 说明 |
|------|------|
| `amusement_program_basic_info` | 基础信息（节目ID、名称、类型、介绍、坐标、区域、点击数、评论数） |
| `amusement_program_detail_info` | 详情信息（开放时间、无障碍设施、游客须知、是否附近显示） |
| `amusement_program_file_info` | 文件信息（图片、视频、音频） |

### 核心功能

| 接口 | 说明 |
|------|------|
| `getAmusementRidesList` | 获取游乐项目列表（支持分页、排序、距离计算） |
| `getAmusementRidesDetail` | 获取游乐项目详情 |
| `getScenicTypeFirstPart` | 获取景点字典类型第一部分 |

### 业务特点

- **支持多租户隔离**
- 软删除机制（status/deleted 字段）
- 支持按距离排序
- 支持计算步行时间
- 支持按等待时间排序
- 支持多语言音频（中文/英文）
- 无障碍设施使用 JSON 格式存储
- **文件信息增强**：返回文件信息时包含文件 ID

### VO 字段

**AmusementRidesReqVO**:
- 基础: pageNo, pageSize, scenicType, sortType, sortOrder, lat, lng

**AmusementRidesRespVO**:
- 基础: amusementId, amusementName, lat, lng, areaId, areaIdValue, isFee, waitingTime, distance, walkTime, smallThumUrl

**AmusementRidesDetailRespVO**:
- 基础: amusementId, amusementName, areaId, areaIdValue, isGuideMap, amusementIntroduction, lat, lng, isFee, waitingTime
- 详情: accessibleFacilities, accessibilityCustom, isNearbyDisplay, visitorNotice, openingStartTime, openingEndTime, flowIndex, fireIndex
- 文件: image, video, audioList

### 文件结构

```
yudao-module-system/.../amusementRides/
├── controller/
│   └── app/
│       └── AmusementRidesController.java
├── service/
│   ├── AmusementRidesService.java
│   └── impl/AmusementRidesServiceImpl.java
└── vo/
    ├── AmusementRidesReqVO.java
    ├── AmusementRidesRespVO.java
    └── AmusementRidesDetailRespVO.java
```

---

## agentBackend 模块（演出节目时间管理）

### 数据结构

共 **2 张表**：

| 表名 | 说明 |
|------|------|
| `performance_schedule` | 演出时间表主表（名称、使用时间范围、状态等） |
| `performance_schedule_detail` | 演出时间表详情（节目、时间、地点等） |

### 核心功能

| 接口 | 说明 |
|------|------|
| `getPerformanceScheduleData` | 获取演出时间数据列表 |
| `saveOrUpdatePerformanceScheduleData` | 保存或更新演出时间数据 |
| `getPerformanceScheduleDetailData` | 获取演出时间详情数据 |
| `activateOrDeactivate` | 激活或禁用演出时间 |
| `archiveForScheduleData` | 归档演出时间 |
| `deleteForScheduleData` | 删除演出时间 |
| `exportPerformanceScheduleDetailData` | 导出演出时间数据 |
| `createImportTemplate` | 创建导入模板 |
| `importPerformanceScheduleDetailData` | 导入演出时间数据 |

### 导入演出时间数据业务逻辑

`importPerformanceScheduleDetailData` 接口用于从 Excel 文件批量导入演出时间数据，核心业务逻辑如下：

#### 1. 文件校验
- 文件非空、大小 ≤ 10MB
- 文件名必须包含 **"演出时间表导入模版"**

#### 2. Excel 列结构（共17列，索引0-16）

| 列索引 | 字段 | 说明 |
|--------|------|------|
| 0 | 演出时间表名称 | 主表名称，用于分组 |
| 1 | 时间表使用开始时间 | 自动补全时间（06:00:00） |
| 2 | 时间表使用结束时间 | 自动补全时间（23:00:00） |
| 3 | 演出节目大类 | 如"舞蹈表演" |
| 4 | 演出节目 | 根据中文名称查ID |
| 5 | 推荐指数 | 1-5 |
| 6 | 演出日期 | 周二,周四 或 2025-11-25,2025-11-27 |
| 7-15 | 各时间段 | 12:00前、13:00、14:00前...20:00后 |
| 16 | 表演地点/区域 | 查询 scenic_spot_coordinate_info 表 |

#### 3. 表演地点/区域查询
- 从 `scenic_spot_coordinate_info` 表查询（**排除 relation_type=3 的数据**）
- 查询条件：`scenic_spot_name = ? AND deleted = 0 AND relation_type != 3`
- 返回匹配记录的 `area_id` 作为表演地点/区域

#### 4. 关联更新（performanceLocationIds）
- 按演出节目ID分组，收集同一节目在同一时间表中的所有表演地点/区域
- 批量更新节目的 `performance_location_ids`（地点ID列表）
- `performance_location` 取最后一个地点作为单点区域信息

#### 5. 导入后处理
- 导入完成后**只禁用已经开启（isStart=1）的数据**
- 禁用条件：`deleted=0 AND scenicType=1 AND isArchive=0 AND isStart=1`
- 避免影响未开启或已归档的数据

#### 6. 返回信息
- 成功创建的时间表数量、导入的演出时间数据条数
- 部分行数据存在的问题（警告）
- 严重错误信息

### 业务特点

- **支持多租户隔离**
- 软删除机制（deleted 字段）
- 支持演出时间冲突检测
- 支持批量导入/导出
- 支持演出时间归档
- 支持按时间段和节目类型管理

### VO 字段

**PerformanceScheduleDataReqVO**:
- 基础: performanceTimeName, pageNo, pageSize, idList

**PerformanceScheduleDataRespVO**:
- 基础: id, performanceTimeName, useTimeStart, useTimeEnd, isStart, userName, updateTime, programmeCount
- 详情: timetableConfigurationList

**SavePerformanceScheduleDataReqVO**:
- 基础: id, performanceTimeName, useTimeStart, useTimeEnd
- 详情: timetableConfigurationList

**PerformanceScheduleDetailDataRespVO**:
- 基础: detailId, performanceProgramCategory, performanceProgram, performanceProgramValue, recommendIndex, performanceTypeId, performanceDateFormat, byWeek, byDateStart, beforeTwelve, thirteen, fourteen, fifteen, sixteen, seventeen, eighteen, nineteen, twentyAfter, performanceLocationArea, performanceDuration

### 文件结构

```
yudao-module-system/.../agentBackend/
├── controller/
│   └── admin/
│       └── PerformanceScheduleController.java
├── service/
│   ├── PerformanceScheduleService.java
│   └── impl/PerformanceScheduleServiceImpl.java
├── dal/
│   ├── dataobject/
│   │   ├── PerformanceSchedule.java
│   │   └── PerformanceScheduleDetail.java
│   └── mysql/
│       ├── PerformanceScheduleMapper.java
│       └── PerformanceScheduleDetailMapper.java
└── vo/
    ├── PerformanceScheduleDataReqVO.java
    ├── PerformanceScheduleDataRespVO.java
    ├── PerformanceScheduleDetailDataRespVO.java
    └── SavePerformanceScheduleDataReqVO.java
```

---

## shoppingFacility 多租户改造（已完成）

### 改造内容

1. **数据库修改**：
   - 为 `shopping_facility_file_info` 表添加 `tenant_id` 字段
   - 从 `shopping_facility_basic_info` 关联获取 `tenant_id` 并更新到 `file_info` 表
   - 添加多租户查询索引

2. **代码修改**：
   - 移除所有 DO 类的 `@TenantIgnore` 注解
   - 确保实体类继承 `TenantBaseDO`
   - 统一使用框架标准字段（creator/updater/deleted）

3. **改造后效果**：
   - MyBatis Plus 租户拦截器自动在所有 SQL 的 WHERE 条件中注入 `tenant_id = ?`
   - 各租户只能看到自己租户下的服务设施数据
   - 现有数据（tenant_id=1）保持不变

### 文件位置

- DO 类: `yudao-module-system/.../dal/dataobject/shoppingFacility/`
- Service: `yudao-module-system/.../service/shoppingFacility/`
- Controller: `yudao-module-system/.../controller/admin/shoppingFacility/`

---

## infra_job 定时任务运行机制

### 核心运行机制

1. **数据存储**：
   - 任务配置存储在 `infra_job` 表中，包含任务名称、状态、处理器名称、参数、Cron 表达式等信息
   - 任务执行日志存储在 `infra_job_log` 表中

2. **调度管理**：
   - 使用 `SchedulerManager` 类管理 Quartz 调度器
   - 当任务创建、更新、启动/停止时，会同步到 Quartz 调度器中

3. **任务执行**：
   - 任务通过 `handlerName` 关联到 Spring 容器中的 `JobHandler` 实现类
   - Quartz 按照 Cron 表达式定时触发任务，执行对应 `JobHandler` 的 `execute` 方法
   - 支持任务重试机制（可配置重试次数和间隔）
   - 支持任务执行超时监控

4. **状态管理**：
   - INIT: 初始化状态
   - NORMAL: 正常运行状态
   - STOP: 暂停状态

### 主要流程

1. **任务创建**：
   - 验证 Cron 表达式有效性
   - 检查处理器名称唯一性
   - 验证 JobHandler 实现类是否存在
   - 插入数据库
   - 添加到 Quartz 调度器
   - 更新状态为 NORMAL

2. **任务执行**：
   - Quartz 根据 Cron 表达式触发任务
   - 执行对应 JobHandler 的 execute 方法
   - 记录执行日志（开始、结束、结果）
   - 如执行失败且配置了重试，则进行重试

3. **任务管理**：
   - **启动/停止**：更新数据库状态，同步到 Quartz
   - **手动触发**：直接调用 Quartz 触发任务
   - **同步**：从数据库读取所有任务，重新同步到 Quartz
   - **删除**：从数据库和 Quartz 中删除任务

### 关键组件

- **JobDO**：任务数据模型，对应 infra_job 表
- **JobServiceImpl**：任务管理服务，处理任务的增删改查
- **SchedulerManager**：Quartz 调度管理器，负责与 Quartz 交互
- **JobHandler**：任务处理器接口，具体任务逻辑的实现

### 执行流程示例

1. 系统启动时，`SchedulerManager` 初始化 Quartz 调度器
2. Quartz 从自身的 `qrtz_*` 表恢复已注册的触发器（**注意：此步骤不读 `infra_job` 表**）
3. Quartz 根据 Cron 表达式定时触发任务
4. 任务执行时，调用对应的 `JobHandler` 实现类的 `execute` 方法
5. 执行完成后，记录执行日志到 `infra_job_log` 表

> **重要：`syncJob()` 不会在启动时自动调用**
>
> Flyway 脚本将新 Job 插入 `infra_job` 表后，该 Job **不会**自动注册到 Quartz 的 `qrtz_*` 表中。需要手动调用同步 API：
>
> ```bash
> # 1. 登录获取 accessToken
> curl -s -X POST http://localhost:8000/admin-api/system/auth/login \
>   -H "Content-Type: application/json" -H "tenant-id: 1" \
>   -d '{"username":"admin","password":"admin123"}'
>
> # 2. 调用 sync API，将 infra_job 全量同步到 qrtz_* 表
> curl -s -X POST http://localhost:8000/admin-api/infra/job/sync \
>   -H "Authorization: Bearer {token}" -H "tenant-id: 1"
>
> # 3. 手动触发某个 Job（如 id=37）
> curl -s -X PUT "http://localhost:8000/admin-api/infra/job/trigger?id=37" \
>   -H "Authorization: Bearer {token}" -H "tenant-id: 1"
> ```
>
> - `syncJob()` 逻辑：遍历 `infra_job` 全表 → 先 `deleteJob` 再 `addJob`（注册到 `qrtz_*`）→ 若 `status=STOP(2)` 则 `pauseJob`
> - `status=INIT(0)` 和 `status=NORMAL(1)` 都会被注册到 Quartz 并正常调度
> - `status=STOP(2)` 会被注册但立即暂停
> - 前提条件：`application-local.yaml` 中 `QuartzAutoConfiguration` 不能被排除（需注释掉排除行）

### 文件位置

- **数据模型**：`yudao-module-infra/src/main/java/cn/iocoder/yudao/module/infra/dal/dataobject/job/`
- **服务实现**：`yudao-module-infra/src/main/java/cn/iocoder/yudao/module/infra/service/job/`
- **任务处理器**：`yudao-module-infra/src/main/java/cn/iocoder/yudao/module/infra/job/`
- **调度管理**：`yudao-framework/yudao-spring-boot-starter-quartz/src/main/java/cn/iocoder/yudao/framework/quartz/core/scheduler/`

---

## Flyway 数据库版本管理工具

### 核心功能

Flyway 是一个数据库版本管理工具，用于自动化管理数据库结构的变更。项目使用 Flyway 来管理数据库迁移脚本，确保数据库结构与代码保持同步。

### 配置说明

#### 1. 核心配置

在 `application.yaml` 中配置：

```yaml
# Flyway 数据库迁移配置
spring:
  flyway:
    enabled: true # 是否启用 Flyway，设置为 false 可禁用迁移
    baseline-on-migrate: true # 首次执行时自动创建基线
    locations: classpath:db/migration # 迁移脚本位置
    table: flyway_schema_history # 历史记录表名
    validate-on-migrate: true # 执行迁移前验证
    encoding: UTF-8 # 脚本编码
    out-of-order: false # 严格按照版本顺序执行
    clean-disabled: true # 禁用清理功能，生产环境必须设置为 true
```

#### 2. 环境配置

各环境配置文件中的 Flyway 开关：

| 环境 | 配置文件 | 默认配置 | 说明 |
|-----|---------|---------|------|
| 本地环境 | `application-local.yaml` | `enabled: true` | 开发时自动执行迁移 |
| 测试环境 | `application-dev.yaml` | `enabled: true` | 测试时自动执行迁移 |
| 生产环境 | `application-prod.yaml` | `enabled: false` | 建议手动执行，避免自动迁移风险 |

**临时禁用 Flyway 的方法**：

1. **修改配置文件**：将 `enabled: true` 改为 `enabled: false`
2. **命令行参数**：启动时添加 `--spring.flyway.enabled=false`
   ```bash
   java -jar yudao-server.jar --spring.profiles.active=local --spring.flyway.enabled=false
   ```
3. **环境变量**：设置 `SPRING_FLYWAY_ENABLED=false`

#### 3. 迁移脚本目录

迁移脚本存储在：`yudao-server/src/main/resources/db/migration/`

### 迁移脚本类型

| 脚本类型 | 命名格式 | 执行顺序 | 用途 |
|---------|---------|---------|------|
| 版本化脚本 | `V{版本号}__{描述}.sql` | 按版本号顺序 | 表结构变更、索引创建等 |
| 可重复执行脚本 | `R__{描述}.sql` | 每次启动都执行 | 数据初始化、配置更新等 |

### 现有迁移脚本

| 脚本文件 | 作用 | 类型 |
|---------|------|------|
| `V1__init_schema.sql` | 初始化系统基础表结构 | 版本化脚本 |
| `V2__business_tables.sql` | 初始化业务表结构 | 版本化脚本 |
| `V3__quartz_tables.sql` | 初始化 Quartz 定时任务表 | 版本化脚本 |
| `R__business_data.sql` | 初始化业务数据 | 可重复执行脚本 |

### 执行流程

1. **应用启动时**：
   - Flyway 检查 `flyway_schema_history` 表
   - 按版本顺序执行未执行过的迁移脚本
   - 记录执行历史到历史表

2. **迁移脚本执行**：
   - 版本化脚本：只执行一次
   - 可重复执行脚本：每次启动都执行

### 使用方法

#### 1. 控制是否执行迁移

**通过配置文件控制**（推荐）：
```yaml
spring:
  flyway:
    enabled: true  # true: 执行迁移, false: 跳过迁移
```

**通过命令行临时控制**：
```bash
# 启用迁移（默认）
java -jar yudao-server.jar --spring.profiles.active=local

# 禁用迁移
java -jar yudao-server.jar --spring.profiles.active=local --spring.flyway.enabled=false
```

**通过环境变量控制**：
```bash
export SPRING_FLYWAY_ENABLED=false
java -jar yudao-server.jar --spring.profiles.active=local
```

#### 2. 添加新表结构

创建新的版本化脚本，例如：`V4__new_feature.sql`

```sql
-- V4__new_feature.sql
-- 添加新功能的表结构
CREATE TABLE IF NOT EXISTS new_feature_table (
    id BIGSERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    tenant_id BIGINT NOT NULL DEFAULT 1,
    creator VARCHAR(64),
    updater VARCHAR(64),
    create_time TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    update_time TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    deleted INTEGER NOT NULL DEFAULT 0
);
```

#### 3. 修改表结构

创建新的版本化脚本，例如：`V5__alter_table.sql`

```sql
-- V5__alter_table.sql
-- 修改表结构
ALTER TABLE existing_table ADD COLUMN new_column VARCHAR(100);
```

#### 4. 初始化数据

修改 `R__business_data.sql` 或创建新的可重复执行脚本

```sql
-- R__new_data.sql
-- 初始化新数据
INSERT INTO new_feature_table (name, tenant_id, creator)
VALUES ('测试数据', 1, '1')
ON CONFLICT DO NOTHING;
```

### 注意事项

1. **版本号**：版本号必须唯一，且按顺序递增
2. **脚本内容**：
   - 使用 `IF NOT EXISTS` 确保幂等性
   - 避免使用 `DROP TABLE` 等危险操作
   - 考虑数据迁移的向后兼容性
3. **执行顺序**：严格按照版本号顺序执行
4. **生产环境**：
   - 确保 `clean-disabled: true`
   - 在测试环境验证脚本后再部署到生产

### 优势

- **自动化**：自动执行数据库迁移，无需手动执行 SQL
- **版本控制**：所有数据库变更都有版本记录
- **幂等性**：相同的脚本重复执行不会导致错误
- **可追踪**：通过历史表可以查看所有执行过的迁移
- **团队协作**：多个开发者可以同时修改数据库结构

### 常见问题

1. **迁移失败**：
   - 检查 SQL 语法是否正确
   - 检查数据库连接是否正常
   - 检查权限是否足够

2. **版本冲突**：
   - 确保团队成员使用不同的版本号
   - 定期合并代码，避免版本冲突

3. **数据丢失**：
   - 备份数据库后再执行迁移
   - 编写脚本时考虑数据安全性

通过 Flyway 工具，项目实现了数据库版本的自动化管理，确保了数据库结构与代码的同步，提高了开发效率和系统稳定性。

---

## file 模块（文件管理）

### 核心功能

| 接口 | 说明 |
|------|------|
| `fileUpload` | OSS 文件上传 |
| `downloadFile` | 文件下载 |
| `deleteUploadFile` | 删除文件 |
| `deleteFileInfo` | 逻辑删除文件信息（支持按关联类型和ID删除） |

### 业务特点

- **集中式文件管理**：统一处理所有模块的文件上传、下载和删除操作
- **支持多租户隔离**
- **逻辑删除机制**：通过 `deleteFileInfo` 方法实现文件信息的逻辑删除
- **关联类型管理**：使用整数类型表示关联类型（1=景点, 2=节目, 3=游乐项目, 4=服务设施）
- **OSS 集成**：直接操作阿里云 OSS 存储

### VO 字段

**DeleteFileInfoReqVO**:
- 关联类型: relationType (1=景点, 2=节目, 3=游乐项目, 4=服务设施)
- 关联ID: relationId
- 文件ID: fileId (可选，用于精确定位)
- 文件路径: filePath (可选，用于直接删除 OSS 文件)

### 文件结构

```
yudao-module-system/.../file/
├── controller/
│   └── admin/
│       └── file/
│           ├── FilesController.java
│           └── vo/
│               └── DeleteFileInfoReqVO.java
```

---

## announcement 模块（公告管理）

### 数据结构

共 **1 张表**：

| 表名 | 说明 |
|------|------|
| `scenic_announcement` | 公告表（内容、平台类型、景点ID、是否生效） |

### 核心字段

| 字段 | 类型 | 说明 |
|------|------|------|
| id | bigint | 主键ID |
| content | varchar(30) | 公告内容(30字内) |
| platform_type | tinyint(1) | 平台类型(1-智能体,2-H5) |
| scenic_spot_id | bigint | 景点ID(取 tenantId,用户传参) |
| is_effective | tinyint(1) | 是否生效(0-否,1-是) |
| create_time | datetime | 创建时间 |
| update_time | datetime | 更新时间 |
| deleted | tinyint(1) | 逻辑删除 |
| creator | varchar(64) | 创建者 |
| updater | varchar(64) | 更新者 |
| tenant_id | bigint | 租户ID |

### 核心功能

| 接口 | 说明 |
|------|------|
| `getAnnouncementPage` | 分页查询公告列表(支持按 platform_type, scenic_spot_id, is_effective 筛选) |
| `getAnnouncement` | 获取公告详情 |
| `createAnnouncement` | 创建公告(带平台互斥校验) |
| `updateAnnouncement` | 编辑公告(已生效禁止编辑) |
| `deleteAnnouncement` | 删除公告(已生效禁止删除) |
| `updateAnnouncementStatus` | 切换公告状态(核心:自动替换同平台同景点的其他公告) |
| `getAnnouncementAppPage` | H5: 获取公告列表 |
| `getActiveAnnouncement` | H5: 获取当前生效公告 |

### 业务特点

- **支持多租户隔离**（TenantBaseDO）
- **平台互斥校验**：同一 `platform_type` + `scenic_spot_id` 组合下，只能有一条生效公告
- **已生效公告限制**：已生效公告禁止编辑、删除
- **状态自动替换**：开启生效时，自动将同平台同景点的其他公告置为失效
- **软删除机制**（deleted 字段）
- **支持 H5 前台获取公告**
- **platformTypeValue 转义**：1-智能体, 2-H5

### VO 字段

**AnnouncementPageReqVO** (继承 PageParam):
- 筛选: content(模糊), platformType(可选), scenicSpotId(可选), isEffective(可选)

**AnnouncementSaveReqVO**:
- 基础: id(编辑时使用)
- 必填: content(30字内), platformType(1或2), scenicSpotId
- 可选: isEffective(默认false)

**AnnouncementRespVO**:
- 基础: id, content, platformType, platformTypeValue(1-智能体,2-H5), scenicSpotId
- 状态: isEffective
- 时间: createTime, updateTime

**AnnouncementAppReqVO**:
- 基础: pageNum, pageSize
- 筛选: platformType(可选)

**AnnouncementAppRespVO**:
- 基础: id, content, platformType, platformTypeValue(1-智能体,2-H5)
- 状态: isEffective

**AnnouncementActiveRespVO**:
- 基础: id, content, platformType, platformTypeValue(1-智能体,2-H5)

### 文件结构

```
yudao-module-system/.../announcement/
├── controller/
│   ├── admin/
│   │   └── announcement/
│   │       ├── AnnouncementController.java
│   │       └── vo/
│   │           ├── AnnouncementPageReqVO.java
│   │           ├── AnnouncementRespVO.java
│   │           ├── AnnouncementSaveReqVO.java
│   │           └── StatusUpdateReqVO.java
│   └── app/
│       └── announcement/
│           ├── AnnouncementAppController.java
│           └── vo/
│               ├── AnnouncementAppReqVO.java
│               ├── AnnouncementAppRespVO.java
│               └── AnnouncementActiveRespVO.java
├── service/
│   ├── AnnouncementService.java
│   └── impl/
│       └── AnnouncementServiceImpl.java
├── dal/
│   ├── dataobject/
│   │   └── announcement/
│   │       └── AnnouncementDO.java
│   └── mysql/
│       └── announcement/
│           └── AnnouncementMapper.java
└── enums/
    └── ErrorCodeConstants.java (新增公告相关错误码)
```

### 核心业务逻辑

#### 1. 平台互斥校验
```java
// 检查同 platform_type + scenic_spot_id 组合下是否已有生效公告
private boolean checkPlatformScenicHasEffectiveAnnouncement(
    Integer platformType, Long scenicSpotId, Long excludeId) {
    // query: platform_type = ? AND scenic_spot_id = ? AND is_effective = 1 AND deleted = 0
    // if (excludeId != null) query AND id != ?
    return count(wrapper) > 0;
}
```

#### 3. 创建公告
- 校验同平台同景点是否已有生效公告
- 如有，抛出异常："当前平台(类型=X, 景点=Y)已有生效公告,不可创建"
- 设置 `is_effective` 默认为 false

#### 4. 编辑公告
- 已生效公告禁止编辑
- 修改 `platform_type` 或 `scenic_spot_id` 时需重新校验互斥
- 如新平台同景点有生效公告，抛出异常

#### 5. 删除公告
- 已生效公告禁止删除
- 逻辑删除（修改 deleted 字段）

#### 6. 状态切换（核心业务）
```java
@Transactional
public void updateAnnouncementStatus(Long id, Boolean isEffective) {
    // 关闭生效: 直接操作
    if (!isEffective) {
        announcement.setIsEffective(false);
        updateById(announcement);
        return;
    }
    
    // 开启生效: 先将同 platform_type + scenic_spot_id 组合的其他公告置为失效
    if (checkPlatformScenicHasEffectiveAnnouncement(...)) {
        // 将同平台同景点的其他公告置为失效
        update(updateWrapper);
    }
    
    // 开启当前公告
    announcement.setIsEffective(true);
    updateById(announcement);
}
```

### 前端调用建议

#### 1. 分页查询
```javascript
// GET /api/admin/announcement/page
// 参数: pageNum, pageSize, content(可选), platformType(可选), scenicSpotId(可选), isEffective(可选)
```

#### 2. 创建公告
```javascript
// POST /api/admin/announcement/create
// Body: { content, platformType, scenicSpotId, isEffective }
// 异常: 同平台同景点已有生效公告
```

#### 3. 编辑公告
```javascript
// PUT /api/admin/announcement/update
// Body: { id, content, platformType, scenicSpotId, isEffective }
// 异常: 已生效公告禁止编辑
```

#### 4. 删除公告
```javascript
// DELETE /api/admin/announcement/delete?id=1
// 异常: 已生效公告禁止删除
```

#### 5. 状态切换
```javascript
// PATCH /api/admin/announcement/update-status?id=1
// Body: { isEffective: true }
// 前端提示: "当前平台已有公告，确认要替换吗？"
// 后端自动: 将同平台同景点的其他公告置为失效
```

#### 6. H5 获取公告
```javascript
// GET /api/app/announcement/active?platformType=1
// 返回: 当前 tenantId + platformType 下的生效公告
```

### 数据库索引

```sql
-- 联合索引: platform_type + scenic_spot_id + is_effective + deleted
KEY idx_platform_scenic_effective (platform_type, scenic_spot_id, is_effective, deleted)

-- 租户索引
KEY idx_tenant_id (tenant_id, deleted)

-- 单字段索引
KEY idx_scenic_spot_id (scenic_spot_id)
```

### 错误码

| 错误码 | 说明 |
|--------|------|
| 1_002_029_000 | 公告不存在 |
| 1_002_029_001 | 当前平台(类型=X, 景点=Y)已有生效公告,不可操作 |
| 1_002_029_002 | 公告已生效,不可编辑 |
| 1_002_029_003 | 公告已生效,不可删除 |

---

## Kedn 第三方接口

### 接口说明

为第三方系统提供数据查询接口，需要进行接口认证。

| 接口 | 方法 | 路径 | 说明 |
|------|------|------|------|
| 获取公告列表 | POST | `/app-api/system/kedn/getAnnouncementData` | 第三方系统获取公告数据 |
| 获取路线管理数据 | POST | `/app-api/system/kedn/getRouteManagementData` | 第三方系统获取路线管理数据 |
| 获取打卡景点数据 | POST | `/app-api/system/kedn/getCheckInData` | 第三方系统获取打卡景点数据 |

### 认证机制

采用 **时间戳 + 签名** 的认证方式：

| 参数 | 位置 | 说明 |
|------|------|------|
| clientId | Header | 客户端ID |
| secret | Header | 客户端密钥 |
| timestamp | Header | 当前时间戳（毫秒） |
| token | Header | 签名 = MD5(clientId + timestamp + secret) |

**认证规则**：
- 时间戳与服务器时间差不能超过 **5秒**
- token 为 32 位小写 MD5 值

### 核心代码

#### ThirdPartyAuthValidator（第三方认证校验器）

位置：`yudao-module-system/.../util/third/ThirdPartyAuthValidator.java`

```java
@Component
@Slf4j
public class ThirdPartyAuthValidator {

    private static final long MAX_TIMESTAMP_DIFF = 5000L;

    private final OAuth2ClientMapper oAuth2ClientMapper;

    public OAuth2ClientDO validateRequestAndClient(HttpServletRequest request) {
        // 1. 获取请求头参数
        String clientId = request.getHeader("clientId");
        String secret = request.getHeader("secret");
        String timestamp = request.getHeader("timestamp");
        String token = request.getHeader("token");

        // 2. 校验参数非空
        // 3. 校验时间戳（5秒内有效）
        // 4. 校验 Token 签名 = MD5(clientId + timestamp + secret)
        // 5. 校验客户端凭证（数据库查询）
    }
}
```

#### KednAppController（第三方接口控制器）

位置：`yudao-module-system/.../controller/app/thirdParty/kedn/KednAppController.java`

```java
@Tag(name = "库尔德宁")
@RestController
@RequestMapping("/system/kedn")
@Slf4j
public class KednAppController {

    @Autowired
    private KednAppService kednAppService;

    @PostMapping("/getAnnouncementData")
    @PermitAll
    @TenantIgnore
    @Operation(summary = "获取公告列表数据")
    public CommonResult<PageResult<AnnouncementDataRespVO>> getAnnouncementData(
        @Valid @RequestBody AnnouncementDataReqVO reqVO, 
        HttpServletRequest request) {
        log.info("=====>[getAnnouncementData][Kedn获取公告列表数据 reqVO: {},request:{}]", reqVO, request);
        PageResult<AnnouncementDataRespVO> pageResult = kednAppService.getAnnouncementData(reqVO, request);
        return success(pageResult);
    }

    @PostMapping("/getRouteManagementData")
    @PermitAll
    @TenantIgnore
    @Operation(summary = "获取路线管理数据")
    public CommonResult<List<RouteManagementDataRespVO>> getRouteManagementData(
        @Valid @RequestBody RouteManagementDataReqVO reqVO, 
        HttpServletRequest request) {
        log.info("=====>[getRouteManagementData][Kedn获取路线管理数据 reqVO: {},request:{}]", reqVO, request);
        List<RouteManagementDataRespVO> result = kednAppService.getRouteManagementData(reqVO, request);
        return success(result);
    }

    @PostMapping("/getCheckInData")
    @PermitAll
    @TenantIgnore
    @Operation(summary = "获取打卡景点数据")
    public CommonResult<List<CheckInDataRespVO>> getCheckInData(
        @Valid @RequestBody CheckInDataReqVO reqVO, 
        HttpServletRequest request) {
        log.info("=====>[getCheckInData][Kedn获取打卡数据 reqVO: {},request:{}]", reqVO, request);
        List<CheckInDataRespVO> result = kednAppService.getCheckInData(reqVO, request);
        return success(result);
    }
}
```

### 请求参数

**AnnouncementDataReqVO**:

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| pageNo | Integer | 是 | 页码 |
| pageSize | Integer | 是 | 每页条数 |
| isEffective | Boolean | 否 | 是否生效 |
| scenicSpotId | Long | 否 | 景点ID |

**RouteManagementDataReqVO**:

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| scenicSpotId | Long | 否 | 景点ID（默认126） |

**CheckInDataReqVO**:

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| scenicSpotId | Long | 否 | 景点ID（默认126） |

### 响应参数

**AnnouncementDataRespVO**:

| 字段 | 类型 | 说明 |
|------|------|------|
| content | String | 公告内容 |
| isEffective | Boolean | 是否生效 |

**RouteManagementDataRespVO**:

| 字段 | 类型 | 说明 |
|------|------|------|
| routeType | String | 路线类型 |
| routeName | String | 路线名称 |
| routeCoverImage | String | 路线封面图 |
| routes | List<RouteItem> | 路线列表 |

**RouteItem（嵌套类）**:

| 字段 | 类型 | 说明 |
|------|------|------|
| dayNumber | Integer | 行程天数序号(1/2/3...) |
| recommendContent | String | 推荐文案 |
| routeImagePath | String | 路线背景 |
| routeAttraction | List<RouteAttraction> | 路线景点 |

**RouteAttraction（嵌套类）**:

| 字段 | 类型 | 说明 |
|------|------|------|
| imagePath | String | 景点图片 |
| spotName | String | 景点名称 |
| spotIntroduction | String | 景点介绍 |

**CheckInDataRespVO**:

| 字段 | 类型 | 说明 |
|------|------|------|
| spotId | Integer | 景点ID |
| spotName | String | 景点名称 |
| areaId | Integer | 区域ID（字典：performance_area_config） |
| areaIdValue | String | 区域（中文） |
| spotIntroduction | String | 景点介绍 |
| spotBaseInfo | List<Map> | 景点基础信息 |
| accessibleFacilities | List<String> | 无障碍设施 |
| accessibilityCustom | String | 无障碍设施（自定义） |
| visitorNotice | String | 游客须知 |
| isNearbyDisplay | Integer | 附近设施展示（0-不展示、1-展示） |
| flowIndex | Integer | 流量指数 |
| fireIndex | Integer | 火爆指数 |
| image | List<String> | 图片 |
| video | String | 视频 |
| audioList | List<AudioList> | 音频数据 |
| explanationScriptFileUrl | String | 讲解词 |
| lat | Double | 纬度 |
| lng | Double | 经度 |

**AudioList（嵌套类）**:

| 字段 | 类型 | 说明 |
|------|------|------|
| audio | String | 音频 |
| type | Integer | 音频类型（1-中文，2-英文） |

### 调用示例

#### 获取公告列表

```bash
CLIENT_ID="kr_7f2d9s8k3p5x1z0q6w4e7r2t8y0u5i3"
SECRET="kr_9s7d2f5g8h1j0k3l6a4s9d2f5g8h1j0k7l9z3x5c8v7b2n4m6"
BASE_URL="http://10.154.8.113:8020/app-api/system/kedn/getAnnouncementData"

TIMESTAMP=$(python3 -c 'import time; print(int(time.time() * 1000))')
TOKEN=$(echo -n "${CLIENT_ID}${TIMESTAMP}${SECRET}" | md5)

curl -s -X POST "${BASE_URL}" \
  -H "Content-Type: application/json" \
  -H "clientId: ${CLIENT_ID}" \
  -H "secret: ${SECRET}" \
  -H "timestamp: ${TIMESTAMP}" \
  -H "token: ${TOKEN}" \
  -d '{"pageNo":1,"pageSize":10,"isEffective":true,"scenicSpotId":126}' | python3 -m json.tool
```

#### 获取路线管理数据

```bash
CLIENT_ID="kr_7f2d9s8k3p5x1z0q6w4e7r2t8y0u5i3"
SECRET="kr_9s7d2f5g8h1j0k3l6a4s9d2f5g8h1j0k7l9z3x5c8v7b2n4m6"
BASE_URL="http://10.154.8.113:8020/app-api/system/kedn/getRouteManagementData"

TIMESTAMP=$(python3 -c 'import time; print(int(time.time() * 1000))')
TOKEN=$(echo -n "${CLIENT_ID}${TIMESTAMP}${SECRET}" | md5)

curl -s -X POST "${BASE_URL}" \
  -H "Content-Type: application/json" \
  -H "clientId: ${CLIENT_ID}" \
  -H "secret: ${SECRET}" \
  -H "timestamp: ${TIMESTAMP}" \
  -H "token: ${TOKEN}" \
  -d '{"scenicSpotId":126}' | python3 -m json.tool
```

#### 获取打卡景点数据

```bash
CLIENT_ID="kr_7f2d9s8k3p5x1z0q6w4e7r2t8y0u5i3"
SECRET="kr_9s7d2f5g8h1j0k3l6a4s9d2f5g8h1j0k7l9z3x5c8v7b2n4m6"
BASE_URL="http://10.154.8.113:8020/app-api/system/kedn/getCheckInData"

TIMESTAMP=$(python3 -c 'import time; print(int(time.time() * 1000))')
TOKEN=$(echo -n "${CLIENT_ID}${TIMESTAMP}${SECRET}" | md5)

curl -s -X POST "${BASE_URL}" \
  -H "Content-Type: application/json" \
  -H "clientId: ${CLIENT_ID}" \
  -H "secret: ${SECRET}" \
  -H "timestamp: ${TIMESTAMP}" \
  -H "token: ${TOKEN}" \
  -d '{"scenicSpotId":126}' | python3 -m json.tool
```

### 错误码

| 错误码 | 说明 |
|--------|------|
| 1002031000 | 第三方接口认证失败（请求头参数缺失） |
| 1002031001 | 时间戳格式不正确 |
| 1002031002 | 时间戳已过期（超过5秒） |
| 1002031003 | Token签名验证失败 |
| 1002031004 | clientId、secret 错误 |

### 配置说明

**application-sit.yaml** 需要放行接口：

```yaml
yudao:
  security:
    permit-all-urls:
      - /app-api/system/kedn/**
```

### 客户端配置

在 `system_oauth2_client` 表中配置第三方客户端：

| 字段 | 值 |
|------|------|
| client_id | kr_7f2d9s8k3p5x1z0q6w4e7r2t8y0u5i3 |
| secret | kr_9s7d2f5g8h1j0k3l6a4s9d2f5g8h1j0k7l9z3x5c8v7b2n4m6 |
| name | 库尔德宁第三方接口 |
| status | 0（启用） |

### 测试环境

| 环境 | 地址 | 端口 |
|------|------|------|
| 测试环境 | 10.154.8.113 | 8020 |

---

## travelRouteManagement 模块（线路推荐管理）

### 数据结构

共 **2 张表**：

| 表名 | 说明 |
|------|------|
| `travel_route` | 路线主表（路线ID、名称、类型、封面图片、更新时间等） |
| `travel_route_day` | 路线分天配置表（路线ID、天数、景点ID列表、推荐文案、地图图片等） |

### 核心功能

| 接口 | 说明 |
|------|------|
| `getRoutePage` | 分页查询路线列表（支持路线名称模糊搜索、路线类型筛选、包含景点筛选） |
| `getRouteDetail` | 获取路线详情（包含分天行程配置） |
| `createRoute` | 新建路线（包含分天行程配置） |
| `updateRoute` | 编辑路线（包含分天行程配置） |
| `deleteRoute` | 删除路线 |
| `getScenicSpots` | 获取景点列表 |
| `fileUpload` | OSS 文件上传 |
| `downloadFile` | 文件下载 |
| `deleteUploadFile` | 删除文件 |

### 业务特点

- **支持多租户隔离**（继承 TenantBaseDO）
- 软删除机制（deleted 字段）
- 支持分天行程配置
- 支持景点ID列表（JSONB格式存储）
- 支持文件上传/下载/删除
- **数据安全**：使用 BaseDO.clean() 方法防止前端直接修改 creator/updater 字段
- **文件信息增强**：返回文件信息时包含文件名称和URL
- **完善的异常处理**：添加了详细的 try catch 和日志记录

### VO 字段

**RoutePageReqVO** (继承 PageParam):
- 基础: pageNo, pageSize
- 筛选: routeName(模糊), routeTypeId, scenicSpotIds

**RoutePageRespVO**:
- 基础: id, routeName, routeTypeName, scenicSpotNames, updateUserName, updateTime
- 权限: canEdit, canDelete

**RouteSaveReqVO**:
- 基础: routeTypeId, routeName, coverImage({url, name})
- 分天配置: dayConfigs[{day, scenicSpotIds, recommendContent, mapImage({url, name})}]

**RouteDetailRespVO**:
- 基础: id, routeTypeId, routeName, coverImage({url, name})
- 分天配置: dayConfigs[{day, scenicSpotIds, recommendContent, mapImage({url, name})}]

**BaseDataRespVO**:
- 基础: spotId, name

### 文件结构

```
yudao-module-system/.../travelRouteManagement/
├── controller/
│   └── admin/
│       └── travelRouteManagement/
│           ├── TravelRouteManagementController.java
│           └── vo/
│               ├── RoutePageReqVO.java
│               ├── RoutePageRespVO.java
│               ├── RouteSaveReqVO.java
│               ├── RouteDetailRespVO.java
│               └── BaseDataRespVO.java
├── service/
│   ├── travelRouteManagement/
│   │   ├── TravelRouteManagementService.java
│   │   └── impl/
│   │       └── RouteServiceImpl.java
├── dal/
│   ├── dataobject/
│   │   └── travelRoute/
│   │       ├── TravelRouteDO.java
│   │       └── TravelRouteDayDO.java
│   └── mysql/
│       └── travelRoute/
│           ├── TravelRouteMapper.java
│           └── TravelRouteDayMapper.java
└── enums/
    └── ErrorCodeConstants.java (新增路线管理相关错误码)
```

### 核心业务逻辑

#### 1. 路线创建与编辑
- 支持同时保存路线基本信息和分天行程配置
- 编辑时会先删除原有分天配置，再保存新的配置
- 支持图片上传和关联

#### 2. 路线查询
- 支持路线名称模糊搜索
- 支持路线类型筛选
- 支持包含指定景点的路线筛选
- 支持分页查询

#### 3. 路线删除
- 逻辑删除路线主表记录
- 逻辑删除相关的分天配置记录

#### 4. 景点列表获取
- 通过调用ScenicSpotService的getScenicSpots方法获取景点列表
- 支持返回所有状态为1且未删除的景点
- 按景点spotId排序
- 返回BaseDataRespVO格式，包含景点id和名称

### 接口调用关系

| 接口 | 调用关系 |
|------|----------|
| `travelRouteManagement.getScenicSpots` | 调用 `scenicSpotService.getScenicSpots()` |
| `scenicSpotService.getScenicSpots` | 直接查询数据库获取景点列表 |

### 错误码

| 错误码 | 说明 |
|--------|------|
| 1_002_030_000 | 路线不存在 |
| 1_002_030_001 | 同租户下路线名称已存在 |
| 1_002_030_002 | 路线名称长度不能超过30字 |
| 1_002_030_003 | 推荐文案长度不能超过500字 |
| 1_002_030_004 | 每天至少选择1个景点 |
| 1_002_030_005 | 图片格式不正确，仅支持jpg/png格式 |
| 1_002_030_006 | 无权限操作此路线 |
| 1_002_030_007 | 路线查询失败 |
| 1_002_030_008 | 路线创建失败 |
| 1_002_030_009 | 路线更新失败 |
| 1_002_030_010 | 路线删除失败 |
| 1_002_030_011 | 保存分天配置失败 |

---

## ScenicSpotCoordinate 模块（园区景点坐标配置）

### 数据结构

共 **1 张表**：

| 表名 | 说明 |
|------|------|
| `scenic_spot_coordinate_info` | 景点坐标配置表（名称、坐标、区域、关联信息等） |

### 数据库字段

| 字段 | 类型 | 说明 |
|------|------|------|
| id | BIGSERIAL | 主键ID |
| scenic_spot_name | VARCHAR(255) NOT NULL | 名称 |
| scenic_type | INTEGER NOT NULL DEFAULT 1 | 景区类型：1-世界之窗 |
| area_id | INTEGER | 所属区域ID（关联字典表performance_area_config，可选） |
| longitude | NUMERIC(10, 7) NOT NULL | 经度坐标（保留7位小数） |
| latitude | NUMERIC(10, 7) NOT NULL | 纬度坐标（保留7位小数） |
| relation_id | INTEGER | 业务ID（关联各业务表的ID字段） |
| relation_type | INTEGER | 业务类型：1=景点，2=游乐项目，3=购物设施，4=演出节目 |
| tenant_id | BIGINT NOT NULL | 租户ID（多租户标识） |
| creator | VARCHAR(64) | 创建用户 |
| create_time | TIMESTAMP | 创建时间 |
| updater | VARCHAR(64) | 更新用户 |
| update_time | TIMESTAMP | 更新时间 |
| deleted | INTEGER DEFAULT 0 | 是否删除（0-未删除，1-已删除） |

### 核心功能

| 接口 | 方法 | 说明 |
|------|------|------|
| `getScenicSpotCoordinateList` | POST | 获取景点坐标分页列表（支持按名称、区域、类型筛选，支持 relationType 多选） |
| `operateScenicSpotCoordinate` | POST | 景点坐标 CRUD 操作（add/update/delete） |
| `getScenicSpotCoordinateById` | GET | 根据ID获取景点坐标详情 |
| `syncHistoryData` | POST | 同步历史数据到坐标配置表 |

### 业务特点

- **支持多租户隔离**（继承 TenantBaseDO）
- **软删除机制**（@TableLogic 注解）
- **经纬度精度**：使用 NUMERIC(10, 7) 存储，精度约 0.01米
- **统一关联设计**：使用 relation_id + relation_type 关联各业务模块
- **双向数据同步**：业务模块与坐标配置表数据实时同步

### relation_type 业务类型说明

| relation_type | 业务模块 | 关联表 | 关联ID字段 |
|--------------|---------|--------|-----------|
| 1 | 景点 | `scenic_spot_base_info` | spotId |
| 2 | 游乐项目 | `amusement_program_basic_info` | amusementId |
| 3 | 购物设施 | `shopping_facility_basic_info` | shoppingId |
| 4 | 演出节目 | `performance_program_basic_info` | performanceId（预留） |

### VO 字段

**ScenicSpotCoordinatePageReqVO** (继承 PageParam):
- 基础: pageNo, pageSize
- 筛选: id(可选), scenicSpotName(可选,模糊), areaId(可选), relationType(可选,List<Integer>,支持多选)

**ScenicSpotCoordinateReqVO** (继承 PageParam):
- 基础: pageNo, pageSize
- 筛选: id, scenicSpotName(模糊), areaId, relationType, scenicType
- 操作: scenicSpotName, relationType, relationId, scenicType, areaId, longitude, latitude

**ScenicSpotCoordinateRespVO**:
- 基础: id, scenicSpotName, relationType, relationId, areaId, areaName, longitude, latitude, scenicType

### 文件结构

```
yudao-module-system/.../scenicSpotCoordinate/
├── controller/
│   └── admin/
│       └── scenicSpotCoordinate/
│           ├── ScenicSpotCoordinateController.java
│           └── vo/
│               ├── ScenicSpotCoordinatePageReqVO.java
│               ├── ScenicSpotCoordinateReqVO.java
│               └── ScenicSpotCoordinateRespVO.java
├── service/
│   ├── ScenicSpotCoordinateService.java
│   └── impl/
│       └── ScenicSpotCoordinateServiceImpl.java
├── dal/
│   ├── dataobject/
│   │   └── ScenicSpotCoordinateControllerInfo.java
│   └── mysql/
│       └── ScenicSpotCoordinateControllerInfoMapper.java
```

### Flyway 迁移脚本

| 脚本文件 | 作用 |
|---------|------|
| `V5__scenic_spot_coordinate_tenant_refactor.sql` | 创建坐标配置表，包含 relation_id、relation_type 字段 |

---

## 坐标配置双向同步机制

### 概述

坐标配置表（scenic_spot_coordinate_info）与业务模块（景点、游乐项目、购物设施）之间建立了双向数据同步机制，确保两边数据的经纬度信息保持一致。

### 同步方向

#### 正向同步（业务模块 → 坐标配置表）

当业务模块（景点/游乐项目/购物设施）进行增删改操作时，自动同步到坐标配置表：

| 业务操作 | 同步动作 | 同步内容 | 反向同步 |
|---------|---------|---------|---------|
| 新增 | 新增坐标记录 | 名称、区域、经纬度（GCJ-02→WGS-84）、address、业务类型、业务ID | **不调用**（业务表保持GCJ-02） |
| 更新 | 更新坐标记录 | 名称、区域、经纬度（GCJ-02→WGS-84）、address | **不调用**（业务表保持GCJ-02） |
| 删除 | 逻辑删除坐标 | 设置 deleted = 1 | 不调用 |

#### 反向同步（坐标配置表 → 业务模块）

当B端坐标配置页面手动更新坐标时，反向同步经纬度到业务表（**确保写回GCJ-02**）：

| 操作 | 反向同步内容 | 写回坐标系 |
|------|------------|----------|
| B端手动更新坐标（坐标变化） | 同步经纬度到业务表 | **GCJ-02**（原始输入值或WGS-84转GCJ-02） |
| B端手动更新坐标（坐标未变） | 不同步经纬度，仅补全历史null address | - |
| 新增坐标 | 不反向同步 | - |
| 删除坐标 | 不反向同步 | - |

### 同步调用位置

#### 景点模块（ScenicSpotServiceImpl）

| 操作 | 调用位置 | 调用方法 |
|------|---------|---------|
| 新增景点 | `saveBasicInfo()` 方法内，insert 后 | `syncAddCoordinate(relationType=1, spotId, ...)` |
| 更新景点 | `updateBasicInfo()` 方法内，update 后 | `syncUpdateCoordinate(relationType=1, spotId, ...)` |
| 删除景点 | `deleteScenicSpot()` 方法内，删除后 | `syncDeleteCoordinate(relationType=1, spotId)` |

#### 游乐项目模块（AmusementProgramServiceImpl）

| 操作 | 调用位置 | 调用方法 |
|------|---------|---------|
| 新增游乐项目 | `saveBasicInfo()` 方法内，insert 后 | `syncAddCoordinate(relationType=2, amusementId, ...)` |
| 更新游乐项目 | `updateBasicInfo()` 方法内，update 后 | `syncUpdateCoordinate(relationType=2, amusementId, ...)` |
| 删除游乐项目 | `deleteAmusementProgram()` 方法内，删除后 | `syncDeleteCoordinate(relationType=2, amusementId)` |

#### 购物设施模块（ShoppingFacilityServiceImpl）

| 操作 | 调用位置 | 调用方法 |
|------|---------|---------|
| 新增购物设施 | `saveBasicInfo()` 方法内，insert 后 | `syncAddCoordinate(relationType=3, shoppingId, ...)` |
| 更新购物设施 | `updateBasicInfo()` 方法内，update 后 | `syncUpdateCoordinate(relationType=3, shoppingId, ...)` |
| 删除购物设施 | `deleteShoppingFacility()` 方法内，删除后 | `syncDeleteCoordinate(relationType=3, shoppingId)` |

### 同步方法接口（ScenicSpotCoordinateService）

```java
// 正向同步：新增坐标
CommonResult<String> syncAddCoordinate(Integer relationType, Integer relationId, 
    String name, Integer areaId, BigDecimal longitude, BigDecimal latitude, Integer scenicType);

// 正向同步：更新坐标
CommonResult<String> syncUpdateCoordinate(Integer relationType, Integer relationId, 
    String name, Integer areaId, BigDecimal longitude, BigDecimal latitude);

// 正向同步：删除坐标（逻辑删除）
CommonResult<String> syncDeleteCoordinate(Integer relationType, Integer relationId);

// 历史数据同步
CommonResult<String> syncHistoryData();
```

### 反向同步实现

在 `ScenicSpotCoordinateServiceImpl.updateScenicSpotCoordinate()` 方法中，当更新坐标配置时，会根据 relation_type 调用对应业务模块的 Mapper 进行反向同步：

```java
private void reverseSyncCoordinate(Integer relationType, Integer relationId, 
    BigDecimal longitude, BigDecimal latitude) {
    Double lng = longitude != null ? longitude.doubleValue() : null;
    Double lat = latitude != null ? latitude.doubleValue() : null;
    
    if (relationType == 1) {
        scenicSpotBaseInfoMapper.updateCoordinateBySpotId(relationId, lng, lat);
    } else if (relationType == 2) {
        amusementProgramBasicInfoMapper.updateCoordinateByAmusementId(relationId, lng, lat);
    } else if (relationType == 3) {
        shoppingFacilityBasicInfoMapper.updateCoordinateByShoppingId(relationId, lng, lat);
    }
}
```

### 反向同步 Mapper 方法

各业务模块 Mapper 中新增的反向同步方法（使用 @Update 注解）：

**ScenicSpotBaseInfoMapper.java**
```java
@Update("UPDATE scenic_spot_base_info SET longitude = #{longitude}, latitude = #{latitude}, update_time = NOW() WHERE spot_id = #{spotId} AND status = 1 AND deleted = 0")
void updateCoordinateBySpotId(@Param("spotId") Integer spotId, @Param("longitude") Double longitude, @Param("latitude") Double latitude);
```

**AmusementProgramBasicInfoMapper.java**
```java
@Update("UPDATE amusement_program_basic_info SET longitude = #{longitude}, latitude = #{latitude}, update_time = NOW() WHERE amusement_id = #{amusementId} AND status = 1 AND deleted = 0")
void updateCoordinateByAmusementId(@Param("amusementId") Integer amusementId, @Param("longitude") Double longitude, @Param("latitude") Double latitude);
```

**ShoppingFacilityBasicInfoMapper.java**
```java
@Update("UPDATE shopping_facility_basic_info SET longitude = #{longitude}, latitude = #{latitude}, update_time = NOW() WHERE shopping_id = #{shoppingId} AND status = 1 AND deleted = 0")
void updateCoordinateByShoppingId(@Param("shoppingId") Integer shoppingId, @Param("longitude") Double longitude, @Param("latitude") Double latitude);
```

### 历史数据同步

通过调用 `/system/scenicSpotCoordinate/syncHistoryData` 接口，可以批量将现有的景点、游乐项目、购物设施的历史数据同步到坐标配置表：

```java
public CommonResult<String> syncHistoryData() {
    // 1. 同步景点数据（relationType=1）
    List<ScenicSpotBaseInfo> scenicSpots = scenicSpotBaseInfoMapper.selectList(...);
    for (ScenicSpotBaseInfo spot : scenicSpots) {
        if (spot.getLongitude() != null && spot.getLatitude() != null) {
            syncAddCoordinate(1, spot.getSpotId(), spot.getSpotName(), spot.getAreaId(), ...);
        }
    }
    
    // 2. 同步游乐项目数据（relationType=2）
    // 3. 同步购物设施数据（relationType=3）
    
    return CommonResult.success("历史数据同步完成");
}
```

### 测试验证点

| 测试场景 | 验证内容 |
|---------|---------|
| 新增景点 | 坐标配置表自动新增记录（relation_type=1） |
| 更新景点 | 坐标配置表自动更新名称、区域、经纬度 |
| 删除景点 | 坐标配置表逻辑删除 |
| 更新坐标配置（relation_type=1） | 景点表经纬度自动反向更新 |
| 新增游乐项目 | 坐标配置表自动新增记录（relation_type=2） |
| 更新游乐项目 | 坐标配置表自动更新 |
| 删除游乐项目 | 坐标配置表逻辑删除 |
| 更新坐标配置（relation_type=2） | 游乐项目表经纬度自动反向更新 |
| 新增购物设施 | 坐标配置表自动新增记录（relation_type=3） |
| 更新购物设施 | 坐标配置表自动更新 |
| 删除购物设施 | 坐标配置表逻辑删除 |
| 更新坐标配置（relation_type=3） | 购物设施表经纬度自动反向更新 |
| 历史数据同步 | 现有数据批量同步到坐标配置表 |

### 数据库索引

```sql
-- 租户索引
CREATE INDEX idx_scenic_spot_coordinate_tenant ON scenic_spot_coordinate_info(tenant_id);

-- 删除状态索引
CREATE INDEX idx_scenic_spot_coordinate_deleted ON scenic_spot_coordinate_info(deleted);

-- 区域索引
CREATE INDEX idx_scenic_spot_coordinate_area ON scenic_spot_coordinate_info(area_id);

-- 业务类型索引
CREATE INDEX idx_scenic_spot_coordinate_relation_type ON scenic_spot_coordinate_info(relation_type);

-- 联合索引（relation_type + relation_id，非唯一，演出节目可关联多个地点）
CREATE INDEX idx_relation_type_id ON scenic_spot_coordinate_info(relation_type, relation_id);
```

### 修改文件汇总

| 序号 | 文件 | 修改内容 |
|------|------|---------|
| 1 | `V5__scenic_spot_coordinate_tenant_refactor.sql` | 删除 scenic_spot_type，新增 relation_id、relation_type |
| 2 | `ScenicSpotCoordinateControllerInfo.java` | DO 类字段修改 |
| 3 | `ScenicSpotCoordinateReqVO.java` | VO 字段修改 |
| 4 | `ScenicSpotCoordinateRespVO.java` | VO 字段修改 |
| 5 | `ScenicSpotCoordinateControllerInfoMapper.java` | 新增 selectByRelationTypeAndId 方法 |
| 6 | `ScenicSpotBaseInfoMapper.java` | 新增 updateCoordinateBySpotId（反向同步） |
| 7 | `AmusementProgramBasicInfoMapper.java` | 新增 updateCoordinateByAmusementId（反向同步） |
| 8 | `ShoppingFacilityBasicInfoMapper.java` | 新增 updateCoordinateByShoppingId（反向同步） |
| 9 | `ScenicSpotCoordinateService.java` | 新增 syncAdd/update/deleteCoordinate、syncHistoryData |
| 10 | `ScenicSpotCoordinateServiceImpl.java` | 实现正向同步+反向同步方法 |
| 11 | `ScenicSpotCoordinateController.java` | 新增 syncHistoryData 接口 |
| 12 | `ScenicSpotServiceImpl.java` | 在增删改方法中调用正向同步 |
| 13 | `AmusementProgramServiceImpl.java` | 在增删改方法中调用正向同步 |
| 14 | `ShoppingFacilityServiceImpl.java` | 在增删改方法中调用正向同步 |

### ScenicSpotCoordinate 分页查询改造（2026.04）

| 序号 | 文件 | 修改内容 |
|------|------|---------|
| 1 | `ScenicSpotCoordinatePageReqVO.java` | **新建**：继承 PageParam，仅含 relationType(List<Integer>) 筛选条件 |
| 2 | `ScenicSpotCoordinateController.java` | `getScenicSpotCoordinateList` 改为 POST + `@RequestBody` + 使用 ScenicSpotCoordinatePageReqVO |
| 3 | `ScenicSpotCoordinateService.java` | `queryScenicSpotCoordinateByPage` 入参改为 ScenicSpotCoordinatePageReqVO |
| 4 | `ScenicSpotCoordinateServiceImpl.java` | `queryScenicSpotCoordinateByPage` 入参改为 ScenicSpotCoordinatePageReqVO，日志精简 |
| 5 | `ScenicSpotCoordinateControllerInfoMapper.java` | `selectPage` 入参改为 ScenicSpotCoordinatePageReqVO，`.eqIfPresent` 改为 `.inIfPresent`（支持 relationType 多选 IN 查询） |

### 部署注意事项

1. **手动清理数据库**：
   ```sql
   DROP TABLE IF EXISTS scenic_spot_coordinate_info;
   DELETE FROM flyway_schema_history WHERE version = '5';
   ```

2. **启动应用**：Flyway 自动执行 V5 创建新表结构

3. **调用历史数据同步接口**：
   ```
   POST /system/scenicSpotCoordinate/syncHistoryData
   ```

4. **验证同步功能**：测试增删改操作的双向同步是否正常工作

---

## 演出节目地点改造

### 概述

演出节目（PerformanceProgram）的地点信息从字典表迁移到坐标配置表，支持一个节目关联多个地点，包括预设地点和自定义地点。

### 数据结构修改

#### 1. PerformanceProgramBasicInfo 新增字段

| 字段 | 类型 | 说明 |
|------|------|------|
| `performance_location_ids` | JSONB (List<Integer>) | 演出地点ID列表（关联坐标配置表ID） |

#### 2. VO 类新增

**PerformanceProgramOpReqVO 新增字段**：
- `performanceLocationIds`：演出地点ID列表（坐标配置表的ID）
- `customLocations`：自定义地点列表

**CustomLocationVO（新建）**：
| 字段 | 类型 | 说明 |
|------|------|------|
| name | String | 地点名称（必填） |
| areaId | Integer | 区域ID（可选） |
| longitude | Double | 经度（必填） |
| latitude | Double | 纬度（必填） |

**PerformanceProgramOpRespVO 新增字段**：
- `performanceLocationIds`：演出地点ID列表
- `locationDetails`：地点详情列表

**LocationDetailVO（新建）**：
| 字段 | 类型 | 说明 |
|------|------|------|
| locationId | Long | 坐标配置表ID |
| locationName | String | 地点名称 |
| areaId | Integer | 区域ID |
| areaName | String | 区域名称 |
| longitude | BigDecimal | 经度 |
| latitude | BigDecimal | 纬度 |

### 业务流程

#### 新增演出节目

```
前端传入：
├── performanceLocationIds: [1, 2]  // 预设地点（已存在的坐标配置ID）
├── customLocations: [{name:"地点A", lng:113.1, lat:22.5}, {name:"地点B", lng:113.2, lat:22.6}]

后端处理：
├── 1. 验证参数
├── 2. 生成 performanceId
├── 3. 处理自定义地点：
│     ├── 存入 scenic_spot_coordinate_info 表
│     ├── 设置 relation_type=4, relation_id=performanceId
│     ├── 返回新ID：[10, 11]
├── 4. 合并地点ID列表：[1, 2, 10, 11]
├── 5. 保存演出节目基础信息，设置 performanceLocationIds

最终存储：
├── 坐标配置表新增 2 条记录（ID=10, 11）
├── 演出节目表 performanceLocationIds = [1, 2, 10, 11]
```

#### 更新演出节目

```
前端传入：
├── performanceLocationIds: [1, 2, 10]  // 保留的地点ID
├── customLocations: [{name:"地点C", lng:113.3, lat:22.7}]  // 新增自定义地点

后端处理：
├── 1. 查询原有 performanceLocationIds = [1, 2, 10, 11]
├── 2. 新增自定义地点，存入坐标配置表，返回 ID=12
├── 3. 合并ID列表：[1, 2, 10, 12]  // 注意：11 只从 List 移除，坐标配置表不删除
├── 4. 更新演出节目表 performanceLocationIds

最终存储：
├── 坐标配置表：ID=11 保留（只是不再关联此演出节目），新增 ID=12
├── 演出节目表 performanceLocationIds = [1, 2, 10, 12]
```

#### 删除演出节目

```
后端处理：
├── 1. 删除演出节目基础信息（逻辑删除）
├── 2. 删除演出节目详情信息
├── 3. 删除演出节目文件信息
├── 4. 同步删除关联的自定义地点：
│     ├── 查询 relation_type=4, relation_id=performanceId 的所有记录
│     ├── 执行逻辑删除（设置 deleted=1）

最终存储：
├── 演出节目表：逻辑删除
├── 坐标配置表：relation_type=4 且 relation_id=performanceId 的记录逻辑删除
```

### ScenicSpotCoordinateService 新增方法

```java
// 批量新增自定义地点坐标
List<Integer> batchAddCustomLocations(Integer relationType, Integer relationId, List<CustomLocationVO> customLocations);

// 根据坐标配置ID列表查询坐标详情
List<ScenicSpotCoordinateRespVO> queryCoordinatesByIds(List<Integer> locationIds);
```

### 前端调用示例

#### 新增演出节目

```json
POST /system/performanceProgram/add
{
    "performanceName": "大型演出",
    "programType": [1, 2],
    "performanceLocationIds": [1, 2],
    "customLocations": [
        {"name": "演出地点A", "longitude": 113.1234567, "latitude": 22.4567890, "areaId": 5},
        {"name": "演出地点B", "longitude": 113.2345678, "latitude": 22.5678901}
    ],
    "performanceIntroduction": "演出介绍"
}
```

#### 更新演出节目

```json
POST /system/performanceProgram/update
{
    "performanceId": 100,
    "performanceName": "大型演出",
    "performanceLocationIds": [1, 2, 10],
    "customLocations": [
        {"name": "新增地点C", "longitude": 113.3456789, "latitude": 22.6789012}
    ]
}
```

#### 查询演出节目返回

```json
{
    "performanceId": 100,
    "performanceName": "大型演出",
    "performanceLocationIds": [1, 2, 10, 12],
    "locationDetails": [
        {"locationId": 1, "locationName": "世界广场", "longitude": 113.1, "latitude": 22.5},
        {"locationId": 2, "locationName": "前广场", "longitude": 113.2, "latitude": 22.6},
        {"locationId": 10, "locationName": "演出地点A", "longitude": 113.123, "latitude": 22.456},
        {"locationId": 12, "locationName": "新增地点C", "longitude": 113.345, "latitude": 22.678}
    ]
}
```

### 修改文件汇总

| 序号 | 文件 | 修改内容 |
|------|------|---------|
| 1 | `V5__scenic_spot_coordinate_tenant_refactor.sql` | 新增演出节目地点改造：performance_location_ids 字段 |
| 2 | `PerformanceProgramBasicInfo.java` | 新增 performanceLocationIds 字段 |
| 3 | `PerformanceProgramOpReqVO.java` | 新增 performanceLocationIds、customLocations 字段 |
| 4 | `PerformanceProgramOpRespVO.java` | 新增 performanceLocationIds、locationDetails 字段 |
| 5 | `CustomLocationVO.java` | 新建自定义地点VO |
| 6 | `LocationDetailVO.java` | 新建地点详情VO |
| 7 | `ScenicSpotCoordinateService.java` | 新增 batchAddCustomLocations、queryCoordinatesByIds 方法 |
| 8 | `ScenicSpotCoordinateServiceImpl.java` | 实现新增方法 |
| 9 | `PerformanceProgramServiceImpl.java` | 修改增删改查逻辑，处理地点同步 |

---

## WindowTheWorldController 改造（H5演出节目列表）

### 概述

WindowTheWorldController 的演出节目列表和详情接口改造，支持多地点展示，每场演出的地点信息从坐标配置表获取。

### 改造内容

#### 1. TimeData 字段调整

**WindowTheWorldDataRespVO.TimeData 新增字段**：

| 字段 | 类型 | 说明 |
|------|------|------|
| longitude | BigDecimal | 经度（从坐标配置表获取） |
| latitude | BigDecimal | 纬度（从坐标配置表获取） |
| distance | String | 距离（基于该地点计算） |
| walkTime | String | 步行时间（基于该地点计算） |

**原有字段（含义调整）**：
- `performanceLocation`：坐标配置表ID（原为字典表value）
- `performanceLocationValue`：地点名称（从坐标配置表获取）

#### 2. 外层字段移除

移除 `WindowTheWorldDataRespVO` 外层的 `distance` 和 `walkTime` 字段（因为节目地点有多个，距离/时间需放在 TimeData 里）。

#### 3. 排序类型新增

**WindowTheWorldDataReqVO 新增 sortType=3**：

| sortType | 排序类型 | 排序依据 |
|----------|---------|---------|
| 1 | 推荐排序 | 按 performanceId 排序 |
| 2 | 离我最近 | 按第一个 TimeData 的距离排序 |
| 3 | 开场时间最近 | 按 next 字段排序，已结束的排在最后 |

### 数据返回示例

```json
{
  "performanceId": 123,
  "performanceName": "哈卡战舞",
  "next": "09:00",
  "smallThumUrl": "...",
  "timeData": [
    {
      "openTime": ["09:00", "14:00"],
      "performanceLocation": 10,
      "performanceLocationValue": "演出地点A",
      "longitude": 113.123,
      "latitude": 22.456,
      "distance": "0.50km",
      "walkTime": "6分钟"
    },
    {
      "openTime": ["16:00", "19:00"],
      "performanceLocation": 11,
      "performanceLocationValue": "演出地点B",
      "longitude": 113.234,
      "latitude": 22.567,
      "distance": "1.20km",
      "walkTime": "15分钟"
    }
  ]
}
```

### Service 实现要点

#### 注入依赖

```java
@Autowired
private ScenicSpotCoordinateService scenicSpotCoordinateService;
```

#### TimeData 构建逻辑

```java
Integer locationAreaId = scheduleDetail.getPerformanceLocationArea();
if (locationAreaId != null) {
    List<ScenicSpotCoordinateRespVO> coordinates = 
        scenicSpotCoordinateService.queryCoordinatesByIds(Collections.singletonList(locationAreaId));
    
    if (coordinates != null && !coordinates.isEmpty()) {
        ScenicSpotCoordinateRespVO coord = coordinates.get(0);
        timeData.setPerformanceLocation(locationAreaId);
        timeData.setPerformanceLocationValue(coord.getScenicSpotName());
        timeData.setLongitude(coord.getLongitude());
        timeData.setLatitude(coord.getLatitude());
        
        // 计算距离和步行时间
        if (reqVO.getLat() != null && reqVO.getLng() != null 
            && coord.getLatitude() != null && coord.getLongitude() != null) {
            double dist = calculateDistanceWithBaidu(reqVO.getLat(), reqVO.getLng(),
                coord.getLatitude().doubleValue(), coord.getLongitude().doubleValue());
            double distKm = dist / 1000;
            timeData.setDistance(String.format("%.2f", distKm) + "km");
            
            double walkMinutes = distKm / 0.084;
            if (walkMinutes < 1) walkMinutes = 1;
            timeData.setWalkTime(String.format("%.0f", walkMinutes) + "分钟");
        }
    }
}
```

#### sortType=3 排序逻辑

```java
if (reqVO.getSortType() == 3) {
    // 按开场时间最近排序
    respListDate.sort((vo1, vo2) -> {
        String next1 = vo1.getNext();
        String next2 = vo2.getNext();
        
        // 已结束的排在最后
        if (next1 == null && next2 == null) return 0;
        if (next1 == null) return 1;  // vo1 已结束，排在后面
        if (next2 == null) return -1; // vo2 已结束，排在后面
        
        // 比较时间
        try {
            java.time.LocalTime time1 = java.time.LocalTime.parse(next1);
            java.time.LocalTime time2 = java.time.LocalTime.parse(next2);
            return time1.compareTo(time2);  // 时间早的排在前面
        } catch (Exception e) {
            return 0;
        }
    });
}
```

### 修改文件汇总

| 序号 | 文件 | 修改内容 |
|------|------|---------|
| 1 | `WindowTheWorldDataReqVO.java` | 新增 sortType=3 说明，修改 Max 值为 3 |
| 2 | `WindowTheWorldDataRespVO.java` | 移除外层 distance/walkTime，TimeData 新增 longitude、latitude、distance、walkTime |
| 3 | `WindowTheWorldDetailDataRespVO.java` | TimeData 新增 longitude、latitude、distance、walkTime |
| 4 | `WindowTheWorldDataServiceImpl.java` | 注入 ScenicSpotCoordinateService，修改 TimeData 构建，新增 sortType=3 排序逻辑 |

### 排序效果示例

| 节目 | next | 排序位置 |
|------|------|---------|
| 节目A | 09:00 | 第1 |
| 节目B | 10:30 | 第2 |
| 节目C | 14:00 | 第3 |
| 节目D | null（已结束） | 最后 |

---

## WorldWindowScenicSpotController 模块（世界之窗景点 H5）

### 核心功能

| 接口 | 方法 | 路径 | 说明 |
|------|------|------|------|
| 获取世界之窗景点数据 | POST | `/getWorldWindowScenicSpot` | 分页查询景点列表 |
| 获取景点详细数据 | GET | `/worldWindowScenicSpotDetailData` | 获取景点详情（id + type 参数） |
| 景点音频播放词解析 | POST | `/scenicSpotDocumentParsing` | 解析 Word 文档（.doc/.docx） |
| 解析VTT字幕文件内容 | POST | `/scenicSpotVttParsing` | 解析 VTT 字幕文件 |

### 业务特点

- **免登录访问**（使用 @PermitAll）
- **跳过租户隔离**（使用 @TenantIgnore）
- **两种文档解析方式**：
  - `scenicSpotDocumentParsing`：解析 Word 文档，返回纯文本
  - `scenicSpotVttParsing`：解析 VTT 字幕文件，返回完整 VTT 内容（处理 `<v xxx>` 标签）
- **讲解词文件格式**：景点录入、更新、导入只支持 `.vtt` 格式

### scenicSpotVttParsing 解析方法

#### 方法逻辑

| 步骤 | 说明 |
|------|------|
| 1. 参数校验 | URL 不能为空 |
| 2. 格式校验 | URL 必须以 `.vtt` 结尾 |
| 3. 获取吉祥物 | 调用 `getScenicMascotByType(scenicType)` |
| 4. 读取 VTT | 使用 BufferedReader + UTF-8 编码逐行读取 |
| 5. 处理标签 | `<v xxx>` 替换为 `xxx：` |
| 6. 返回结果 | Map 包含 `scenicMascot` 和 `content` |

#### 辅助方法 readVttByUrl

```java
private static String readVttByUrl(String vttUrl) throws Exception {
    StringBuilder content = new StringBuilder();
    try (InputStream netIs = getNetInputStream(vttUrl);
         BufferedReader reader = new BufferedReader(new InputStreamReader(netIs, StandardCharsets.UTF_8))) {
        String line;
        while ((line = reader.readLine()) != null) {
            content.append(line).append("\n");
        }
    }
    // 处理 <v xxx> 标签，替换为 xxx：
    String result = content.toString();
    result = result.replaceAll("<v\\s+(\\S+)>", "$1：");
    return result;
}
```

#### VTT 标签处理

| 原始内容 | 处理后 |
|---------|--------|
| `<v 福龙>我们眼前这座...` | `福龙：我们眼前这座...` |
| `<v 小窗>这座玻璃金字塔...` | `小窗：这座玻璃金字塔...` |

### VO 字段

**ScenicSpotDocumentParsingReqVO**（两个解析接口共用）:

| 字段 | 类型 | 说明 |
|------|------|------|
| id | Long | 景点ID |
| url | String | 文档/VTT 文件链接 |
| scenicType | Integer | 景区类型（默认 1） |

### 返回数据结构

**scenicSpotVttParsing 返回**：

| 字段 | 类型 | 说明 |
|------|------|------|
| scenicMascot | String | 吉祥物信息 |
| content | String | VTT 文件完整内容（已处理 `<v>` 标签） |

### 文件结构

```
yudao-module-system/.../sjzc/
├── controller/
│   └── app/
│       └── WorldWindowScenicSpotController.java
│       └── vo/
│           ├── ScenicSpotDocumentParsingReqVO.java
│           ├── WorldWindowScenicSpotReqVO.java
│           ├── WorldWindowScenicSpotRespVO.java
│           └── WorldWindowScenicSpotDetailDataRespVO.java
├── service/
│   ├── WindowTheWorldDataService.java
│   └── impl/
│       └── WindowTheWorldDataServiceImpl.java
```

### 接口调用示例

```bash
curl -X POST "http://localhost:8000/app-api/system/worldWindowScenicSpotController/scenicSpotVttParsing" \
  -H "Content-Type: application/json" \
  -H "tenant-id: 1" \
  -d '{"url":"https://xxx.oss.com/xxx.vtt","scenicType":1}'
```

### 返回示例

```json
{
  "code": 0,
  "msg": "",
  "data": {
    "scenicMascot": "古小猫",
    "content": "WEBVTT\n\n00:00:00.000 --> 00:00:13.685\n福龙：我们眼前这座晶莹剔透的建筑...\n\n00:00:13.685 --> 00:00:17.579\n小窗：这座玻璃金字塔有什么特别的设计和意义吗？\n..."
  }
}

---

## 演出节目H5模块改造（已完成）

### 改造背景

演出地点信息原本从字典表 `PERFORMANCE_LOCATION_CONFIG` 获取，现改为从坐标配置表 `scenic_spot_coordinate_info` 获取，以支持多地点演出和距离计算功能。

### 改造内容

#### 1. 演出地点来源变更

| 改造前 | 改造后 |
|--------|--------|
| 字典表 `PERFORMANCE_LOCATION_CONFIG` | 坐标配置表 `scenic_spot_coordinate_info` |
| 通过 `dictDataService.getDictData()` 获取地点名称 | 通过 `scenicSpotCoordinateService.queryCoordinatesByIds()` 获取地点详情 |

#### 2. 外层 performanceLocation 设置逻辑

**改造前**：从 `performanceProgramBasicInfo.getPerformanceLocation()` 获取单点地点

**改造后**：
- 优先取 `nextTime`（下一场演出时间）对应的地点（从 `timeToLocationMap` 获取）
- 若 `nextTime` 为 null，fallback 取 `performanceLocationIds` 第一个地点
- 从坐标配置表获取地点名称和经纬度信息

#### 3. TimeData 内层改造

每个 TimeData 代表一个地点的演出时间信息，改造后：

| 字段 | 来源 | 说明 |
|------|------|------|
| performanceLocation | `scheduleDetail.getPerformanceLocationArea()` | 地点ID（坐标配置表ID） |
| performanceLocationValue | `coord.getScenicSpotName()` | 地点名称（从坐标配置表获取） |
| longitude | `coord.getLongitude()` | 经度（从坐标配置表获取） |
| latitude | `coord.getLatitude()` | 纬度（从坐标配置表获取） |
| distance | `calculateDistanceWithBaidu()` | 距离（根据用户坐标计算，仅列表接口） |
| walkTime | `distKm / 0.084` | 步行时间（仅列表接口） |
| next | `getNextPerformanceTimeFromList()` | 该地点的下一场演出时间（新增） |

### 涉及方法

| 方法 | 改造内容 |
|------|---------|
| `getWindowTheWorldData` | 外层 location 取 nextTime 对应地点，TimeData 从坐标配置表获取 |
| `windowTheWorldDetailData` | 外层 location 取 nextTime 对应地点，TimeData 只设置 longitude/latitude |
| `getDataNearWorldWindow` | 外层 location/distance/walkTime 取 nextTime 对应地点，TimeData 不返回前端 |

### 时间→地点映射机制

为支持"下一场演出时间对应的地点"逻辑，新增 `timeToLocationMap`：

```java
Map<String, Integer> timeToLocationMap = new HashMap<>();

for (PerformanceScheduleDetail scheduleDetail : scheduleDetailList) {
    List<String> performanceTimes = getPerformanceTimes(scheduleDetail);
    Integer locationAreaId = scheduleDetail.getPerformanceLocationArea();
    if (locationAreaId != null) {
        for (String time : performanceTimes) {
            timeToLocationMap.put(time.trim(), locationAreaId);
        }
    }
}

// 获取下一场时间
String nextTime = getNextPerformanceTimeFromList(performanceTimeList, currentDate);

// 根据下一场时间获取对应地点
if (nextTime != null) {
    Integer nextLocationId = timeToLocationMap.get(nextTime);
    // ...
}
```

### 改造后返回结构示例

```json
{
  "performanceId": 123,
  "performanceName": "哈卡战舞",
  "next": "09:00",  // 外层：所有地点中最早的下一场时间
  "performanceLocation": 10,  // 外层：nextTime 对应的地点ID
  "performanceLocationValue": "演出地点A",  // 外层：地点名称
  "timeData": [
    {
      "openTime": ["09:00", "14:00"],
      "next": "09:00",  // 内层：该地点的下一场时间
      "performanceLocation": 10,
      "performanceLocationValue": "演出地点A",
      "longitude": 113.123,
      "latitude": 22.456,
      "distance": "0.50km",
      "walkTime": "6分钟"
    },
    {
      "openTime": ["16:00", "19:00"],
      "next": "16:00",  // 内层：该地点的下一场时间
      "performanceLocation": 11,
      "performanceLocationValue": "演出地点B",
      "longitude": 113.234,
      "latitude": 22.567,
      "distance": "1.20km",
      "walkTime": "15分钟"
    }
  ]
}
```

### 文件位置

- Controller: `yudao-module-system/.../controller/app/sjzc/WindowTheWorldController.java`
- ServiceImpl: `yudao-module-system/.../service/sjzc/impl/WindowTheWorldDataServiceImpl.java`
- VO: `yudao-module-system/.../controller/app/sjzc/vo/`

---

## ID类型混淆BUG修复（已完成）

### 问题发现

用户指出批量查询坐标信息时存在ID类型混淆问题：
- `queryCoordinatesByIds(spotIds)` 参数应该是**主键ID**，但H5景点/游乐查询传入的是**业务ID**（spotId/amusementId）
- 正确的查询逻辑应该基于 **scenicType + relationType + relationId** 共同协作

### 问题详情

#### 数据库表结构对比

| 字段 | scenic_spot_coordinate_info | 说明 |
|------|----------------------------|------|
| **id** | BIGSERIAL | 主键（自增序列ID） |
| **relation_id** | INTEGER | 业务ID（景点=spotId，游乐=amusementId） |
| **relation_type** | INTEGER | 业务类型（1=景点，2=游乐，3=购物，4=演出） |
| **scenic_type** | INTEGER | 景区类型（1=世界之窗） |

#### 混淆场景分析

| 模块 | 传入参数 | 错误原因 |
|------|---------|---------|
| **演出节目H5** | 主键ID（`id`字段） | ✅ **正确**：演出导入存储主键ID，查询传入主键ID |
| **景点列表H5** | 业务ID（`spotId`） | ❌ **BUG**：传入业务ID，期望主键ID |
| **景点详情H5** | 业务ID（`spotId`） | ❌ **BUG**：传入业务ID，期望主键ID |
| **游乐列表H5** | 业务ID（`amusementId`） | ❌ **BUG**：传入业务ID，期望主键ID |
| **游乐详情H5** | 业务ID（`amusementId`） | ❌ **BUG**：传入业务ID，期望主键ID |

#### 演出节目逻辑（正确）

**演出导入存储**（Line 987）：
```java
ScenicSpotCoordinateControllerInfo coordinateInfo = 
    mapper.selectByScenicSpotNameExcludingRelationType3(locationValue);
detail.setPerformanceLocationArea(coordinateInfo.getId().intValue());  // ✅ 存储主键ID
```

**演出H5查询**：
```java
Integer locationAreaId = scheduleDetail.getPerformanceLocationArea();  // 主键ID
List<ScenicSpotCoordinateRespVO> coordinates = 
    scenicSpotCoordinateService.queryCoordinatesByIds(Collections.singletonList(locationAreaId));  // ✅ 正确
```

#### 景点/游乐逻辑（BUG）

**景点列表错误**：
```java
List<Integer> spotIds = scenicSpotBaseInfos.stream()
    .map(ScenicSpotBaseInfo::getSpotId)  // ❌ 业务ID
    .collect(Collectors.toList());
List<ScenicSpotCoordinateRespVO> coordinates = 
    scenicSpotCoordinateService.queryCoordinatesByIds(spotIds);  // ❌ 错误：期望主键ID
```

### 改造方案

采用**方案A：新增批量查询方法**

| 决策项 | 说明 |
|--------|------|
| **新增方法** | `queryCoordinatesByRelationIds(scenicType, relationType, relationIds)` |
| **参数语义明确** | relationIds明确表示业务ID |
| **支持批量查询** | 性能优化，避免N+1问题 |
| **保持演出逻辑** | 演出继续使用 `queryCoordinatesByIds()` |

### 新增方法实现

#### Service接口定义

**文件**：`ScenicSpotCoordinateService.java`

```java
/**
 * 根据业务类型和业务ID批量查询坐标信息
 *
 * @param scenicType 景区类型（1=世界之窗）
 * @param relationType 业务类型（1=景点，2=游乐项目，3=购物设施，4=演出节目）
 * @param relationIds 业务ID列表（景点=spotId，游乐=amusementId）
 * @return 坐标信息列表
 */
List<ScenicSpotCoordinateRespVO> queryCoordinatesByRelationIds(
    Integer scenicType, 
    Integer relationType, 
    List<Integer> relationIds
);
```

#### Mapper批量查询方法

**文件**：`ScenicSpotCoordinateControllerInfoMapper.java`

```java
/**
 * 根据业务类型和业务ID批量查询坐标配置
 *
 * @param scenicType 景区类型
 * @param relationType 业务类型
 * @param relationIds 业务ID列表
 * @return 坐标配置列表
 */
default List<ScenicSpotCoordinateControllerInfo> selectByRelationTypeAndIds(
    Integer scenicType,
    Integer relationType,
    List<Integer> relationIds
) {
    if (relationIds == null || relationIds.isEmpty()) {
        return Collections.emptyList();
    }
    return selectList(new LambdaQueryWrapperX<ScenicSpotCoordinateControllerInfo>()
        .eq(ScenicSpotCoordinateControllerInfo::getScenicType, scenicType)
        .eq(ScenicSpotCoordinateControllerInfo::getRelationType, relationType)
        .in(ScenicSpotCoordinateControllerInfo::getRelationId, relationIds)
        .eq(ScenicSpotCoordinateControllerInfo::getDeleted, 0)
    );
}
```

#### ServiceImpl实现

**文件**：`ScenicSpotCoordinateServiceImpl.java`

```java
@Override
public List<ScenicSpotCoordinateRespVO> queryCoordinatesByRelationIds(
    Integer scenicType, 
    Integer relationType, 
    List<Integer> relationIds
) {
    List<ScenicSpotCoordinateRespVO> result = new ArrayList<>();
    if (relationIds == null || relationIds.isEmpty()) {
        return result;
    }

    // 批量查询坐标配置
    List<ScenicSpotCoordinateControllerInfo> infos = 
        scenicSpotCoordinateControllerInfoMapper.selectByRelationTypeAndIds(
            scenicType, relationType, relationIds
        );

    // 转换为VO
    for (ScenicSpotCoordinateControllerInfo info : infos) {
        ScenicSpotCoordinateRespVO vo = new ScenicSpotCoordinateRespVO();
        vo.setId(info.getId());
        vo.setScenicSpotName(info.getScenicSpotName());
        vo.setAreaId(info.getAreaId());
        vo.setLongitude(info.getLongitude());
        vo.setLatitude(info.getLatitude());
        vo.setRelationType(info.getRelationType());
        vo.setRelationId(info.getRelationId());
        vo.setScenicType(info.getScenicType());
        vo.setAddress(info.getAddress());
        
        // 处理区域名称
        if (info.getAreaId() != null) {
            DictDataDO dbDictData = dictDataService.getDictData(
                "PERFORMANCE_AREA_CONFIG", info.getAreaId().toString());
            vo.setAreaName(dbDictData != null ? dbDictData.getLabel() : "未知区域");
        } else {
            vo.setAreaName("无区域");
        }
        
        result.add(vo);
    }

    return result;
}
```

### H5模块改造

#### 景点模块改造

**文件**：`WindowTheWorldDataServiceImpl.java`

**改造位置1**：景点列表（Line 920）

**改造前**：
```java
List<ScenicSpotCoordinateRespVO> coordinates = 
    scenicSpotCoordinateService.queryCoordinatesByIds(spotIds);  // ❌ 错误
```

**改造后**：
```java
Integer scenicType = reqVO.getScenicType();
List<ScenicSpotCoordinateRespVO> coordinates = 
    scenicSpotCoordinateService.queryCoordinatesByRelationIds(
        scenicType, 1, spotIds  // ✅ scenicType + relationType(景点=1) + relationIds
    );
```

**改造位置2**：景点详情（Line 1144）

**改造前**：
```java
List<ScenicSpotCoordinateRespVO> coordinates = 
    scenicSpotCoordinateService.queryCoordinatesByIds(Collections.singletonList(id));  // ❌ 错误
```

**改造后**：
```java
Integer scenicType = type;
List<ScenicSpotCoordinateRespVO> coordinates = 
    scenicSpotCoordinateService.queryCoordinatesByRelationIds(
        scenicType, 1, Collections.singletonList(id)  // ✅ 正确
    );
```

#### 游乐模块改造

**文件**：`AmusementRidesServiceImpl.java`

**改造位置1**：游乐列表（Line 78）

**改造前**：
```java
List<ScenicSpotCoordinateRespVO> coordinates = 
    scenicSpotCoordinateService.queryCoordinatesByIds(amusementIds);  // ❌ 错误
```

**改造后**：
```java
Integer scenicType = reqVO.getScenicType();
List<ScenicSpotCoordinateRespVO> coordinates = 
    scenicSpotCoordinateService.queryCoordinatesByRelationIds(
        scenicType, 2, amusementIds  // ✅ scenicType + relationType(游乐=2) + relationIds
    );
```

**改造位置2**：游乐详情（Line 309）

**改造前**：
```java
List<ScenicSpotCoordinateRespVO> coordinates = 
    scenicSpotCoordinateService.queryCoordinatesByIds(Collections.singletonList(id));  // ❌ 错误
```

**改造后**：
```java
Integer scenicType = type;
List<ScenicSpotCoordinateRespVO> coordinates = 
    scenicSpotCoordinateService.queryCoordinatesByRelationIds(
        scenicType, 2, Collections.singletonList(id)  // ✅ 正确
    );
```

### relationType对应关系

| 模块 | relationType | 说明 |
|------|-------------|------|
| **景点** | `1` | 景点类型 |
| **游乐项目** | `2` | 游乐项目类型 |
| **演出节目** | `4` | 演出节目类型（保持使用原方法） |

### scenicType参数来源

| 模块 | scenicType来源 | 说明 |
|------|---------------|------|
| **景点列表** | `reqVO.getScenicType()` | 从请求参数获取 |
| **景点详情** | `type` 参数 | 从方法参数获取 |
| **游乐列表** | `reqVO.getScenicType()` | 从请求参数获取 |
| **游乐详情** | `type` 参数 | 从方法参数获取 |

### 编译验证

```
✅ BUILD SUCCESS (Total time: 16.501s)
✅ 无语法错误
✅ 所有改造代码编译通过
```

### 修改文件汇总

| 文件 | 改造内容 | 改造行数 |
|------|---------|---------|
| **新增方法** |  |  |
| `ScenicSpotCoordinateService.java` | 新增 `queryCoordinatesByRelationIds()` 方法定义 | 1个方法（约10行） |
| `ScenicSpotCoordinateControllerInfoMapper.java` | 新增 `selectByRelationTypeAndIds()` 批量查询方法 + import List | 1个方法（约20行） |
| `ScenicSpotCoordinateServiceImpl.java` | 实现 `queryCoordinatesByRelationIds()` 方法 | 约40行 |
| **H5景点模块改造** |  |  |
| `WindowTheWorldDataServiceImpl.java` | 景点列表（Line 920）改用新方法 | 约3行修改 |
| `WindowTheWorldDataServiceImpl.java` | 景点详情（Line 1144）改用新方法 | 约2行修改 |
| **H5游乐模块改造** |  |  |
| `AmusementRidesServiceImpl.java` | 游乐列表（Line 78）改用新方法 | 约3行修改 |
| `AmusementRidesServiceImpl.java` | 游乐详情（Line 309）改用新方法 | 约2行修改 |
| **总改造文件** | **6个文件** | **约80行代码** |

### 改造前后对比

#### 景点列表对比

**改造前**（BUG）：
```
取值：spotId（业务ID） → 传入 queryCoordinatesByIds() → 
查询：selectById(主键ID) → ❌ 查询失败 → address=null
```

**改造后**（正确）：
```
取值：spotId（业务ID） → 传入 queryCoordinatesByRelationIds(scenicType, 1, spotIds) → 
查询：selectByRelationTypeAndIds(scenicType, 1, spotIds) → 
条件：scenic_type=1, relation_type=1, relation_id IN spotIds → ✅ 正确查询 → address正确返回
```

### 保持演出逻辑不变

**演出节目H5接口**：继续使用现有方法
- `queryCoordinatesByIds()`：传入主键ID（从 `performanceLocationArea` 获取）
- ✅ 无需改造（演出导入已正确存储主键ID）

### 测试验证建议

#### 接口测试清单

| 接口 | 测试URL | 验证点 |
|------|---------|--------|
| **景点列表** | `POST /app-api/system/worldWindowScenicSpotController/getWorldWindowScenicSpot` | address字段正确返回 |
| **景点详情** | `GET /app-api/system/worldWindowScenicSpotController/worldWindowScenicSpotDetailData?id=1&type=1` | address字段正确返回 |
| **游乐列表** | `POST /app-api/system/amusementRides/getAmusementRidesList` | address字段正确返回 |
| **游乐详情** | `GET /app-api/system/amusementRides/getAmusementRidesDetail?id=100&type=1` | address字段正确返回 |
| **演出列表** | `POST /app-api/system/windowTheWorld/getWindowTheWorldData` | address字段正确返回（保持原逻辑） |

#### 数据验证

```sql
-- 验证数据库relation_id字段与业务ID对应关系
SELECT id, scenic_spot_name, relation_type, relation_id, address 
FROM scenic_spot_coordinate_info 
WHERE relation_type = 1  -- 景点
  AND deleted = 0
LIMIT 5;

-- 验证游乐项目
SELECT id, scenic_spot_name, relation_type, relation_id, address 
FROM scenic_spot_coordinate_info 
WHERE relation_type = 2  -- 游乐
  AND deleted = 0
LIMIT 5;
```

---

## 批量查询address字段BUG修复（已完成）

### 问题发现

在检查H5端address字段改造时，发现**批量查询方法缺少address字段设置**，导致所有H5和B端接口address返回null。

### 问题详情

#### 问题位置

**文件**：`ScenicSpotCoordinateServiceImpl.java`

| 方法 | Line | address字段设置状态 |
|------|------|-------------------|
| 分页查询 `queryScenicSpotCoordinateByPage()` | 79 | ✅ 已设置（Line 79） |
| 单个查询 `queryScenicSpotCoordinateById()` | 225 | ✅ 已设置（Line 225） |
| **批量查询 `queryCoordinatesByIds()`** | 516 | ❌ **缺失（修复前）** → ✅ **已修复（Line 516）** |

#### 问题代码对比

**修复前（Line 507-524）**：

```java
vo.setId(info.getId());
vo.setScenicSpotName(info.getScenicSpotName());
vo.setAreaId(info.getAreaId());
vo.setLongitude(info.getLongitude());
vo.setLatitude(info.getLatitude());
vo.setRelationType(info.getRelationType());
vo.setRelationId(info.getRelationId());
vo.setScenicType(info.getScenicType());
// ❌ 缺少：vo.setAddress(info.getAddress());

if (info.getAreaId() != null) {
    DictDataDO dbDictData = dictDataService.getDictData("PERFORMANCE_AREA_CONFIG", info.getAreaId().toString());
    vo.setAreaName(dbDictData != null ? dbDictData.getLabel() : "未知区域");
} else {
    vo.setAreaName("无区域");
}
```

**修复后（Line 507-525）**：

```java
vo.setId(info.getId());
vo.setScenicSpotName(info.getScenicSpotName());
vo.setAreaId(info.getAreaId());
vo.setLongitude(info.getLongitude());
vo.setLatitude(info.getLatitude());
vo.setRelationType(info.getRelationType());
vo.setRelationId(info.getRelationId());
vo.setScenicType(info.getScenicType());
vo.setAddress(info.getAddress());  // ✅ 新增：设置address字段

if (info.getAreaId() != null) {
    DictDataDO dbDictData = dictDataService.getDictData("PERFORMANCE_AREA_CONFIG", info.getAreaId().toString());
    vo.setAreaName(dbDictData != null ? dbDictData.getLabel() : "未知区域");
} else {
    vo.setAreaName("无区域");
}
```

### 影响范围

#### 全局影响统计

| 模块 | 调用次数 | 影响接口 |
|------|---------|---------|
| **世界之窗H5** (`WindowTheWorldDataServiceImpl`) | **10次** | 演出列表、演出详情、景点列表、景点详情等 |
| **游乐项目H5** (`AmusementRidesServiceImpl`) | **2次** | 游乐项目列表、详情 |
| **演出节目B端** (`PerformanceProgramServiceImpl`) | **1次** | 演出节目查询地点 |
| **游乐项目B端** (`AmusementProgramServiceImpl`) | **1次** | 游乐项目查询地点 |
| **服务设施B端** (`ShoppingFacilityServiceImpl`) | **1次** | 服务设施查询地点 |
| **坐标配置B端** (`ScenicSpotCoordinateController`) | **1次** | B端坐标配置查询 |
| **其他模块** | **4次** | 其他相关业务逻辑 |

**总计**：**20次调用**，涉及**10+个接口**

#### 具体接口影响清单

| 接口类型 | 接口名称 | 修复前状态 | 修复后状态 |
|---------|---------|-----------|-----------|
| H5演出 | 演出列表 (`getWindowTheWorldData`) | ❌ address=null | ✅ 正确返回 |
| H5演出 | 漕出详情 (`windowTheWorldDetailData`) | ❌ address=null | ✅ 正确返回 |
| H5景点 | 景点列表 (`getWorldWindowScenicSpot`) | ❌ address=null | ✅ 正确返回 |
| H5景点 | 景点详情 (`worldWindowScenicSpotDetailData`) | ❌ address=null | ✅ 正确返回 |
| H5游乐 | 游乐列表 (`getAmusementRidesList`) | ❌ address=null | ✅ 正确返回 |
| H5游乐 | 游乐详情 (`getAmusementRidesDetail`) | ❌ address=null | ✅ 正确返回 |
| B端管理 | 演出节目地点查询 | ❌ address=null | ✅ 正确返回 |
| B端管理 | 游乐项目地点查询 | ❌ address=null | ✅ 正确返回 |
| B端管理 | 服务设施地点查询 | ❌ address=null | ✅ 正确返回 |
| B端管理 | 坐标配置查询 | ❌ address=null | ✅ 正确返回 |

### 问题根源分析

| 分析项 | 说明 |
|--------|------|
| **问题类型** | DO → VO映射缺失字段 |
| **问题原因** | V7 Flyway脚本添加address字段后，未同步更新批量查询方法 |
| **发现时机** | H5端address字段改造时发现 |
| **影响程度** | **P0（最高）**：全局性BUG，影响所有H5和B端接口 |
| **修复难度** | 低（仅需添加1行代码） |

### 修复验证

#### 编译验证

```
✅ BUILD SUCCESS (Total time: 16.370s)
✅ 无语法错误
```

#### 代码验证

修复后，`ScenicSpotCoordinateServiceImpl.java` 中有**3处address字段设置**：

| Line | 方法 | 说明 |
|------|------|------|
| 79 | `queryScenicSpotCoordinateByPage()` | ✅ 分页查询（已存在） |
| 225 | `queryScenicSpotCoordinateById()` | ✅ 单个查询（已存在） |
| 516 | `queryCoordinatesByIds()` | ✅ 批量查询（刚修复） |

### 修复效果

#### 修复前问题链条

```
前端调用H5接口
   ↓
H5 Service调用 queryCoordinatesByIds()
   ↓
查询数据库获取address字段（有数据）
   ↓
❌ BUG：未设置到VO中（address丢失）
   ↓
H5 Service尝试设置address（我们添加的逻辑）
   ↓
❌ coord.getAddress() 为null
   ↓
前端收到 address=null
```

#### 修复后正确流程

```
前端调用H5接口
   ↓
H5 Service调用 queryCoordinatesByIds()
   ↓
查询数据库获取address字段（有数据）
   ↓
✅ 正确设置到VO中（vo.setAddress(info.getAddress())）
   ↓
H5 Service设置address（我们添加的逻辑）
   ↓
✅ coord.getAddress() 有数据
   ↓
前端正确显示地址信息
```

### 相关改造记录

此BUG是在执行"H5端address字段改造"时发现的：

1. **先改造H5接口**：添加address字段设置逻辑
2. **发现根本原因**：批量查询方法缺少address字段设置
3. **修复根本原因**：修复批量查询方法
4. **完整解决**：H5接口address字段改造 + 批量查询BUG修复

### 修改文件汇总

| 文件 | 改造内容 |
|------|---------|
| `ScenicSpotCoordinateServiceImpl.java` | 批量查询方法添加address字段设置（Line 516新增1行） |
| `AGENTS.md` | 新增BUG修复文档章节 |

### 历史数据说明

| 数据类型 | address字段状态 | 前端显示 |
|---------|----------------|---------|
| **历史数据** | NULL | 显示为空（数据库中无数据） |
| **新数据** | 有值（高德API返回） | 正确显示地址 |
| **修复后行为** | 保持现状 | 历史数据仍为null，新数据正常显示 |

**历史数据补全建议**：

如需补全历史数据address字段，可执行以下逻辑：

```java
// 批量补全历史数据address字段（可选）
List<ScenicSpotCoordinateControllerInfo> nullAddressRecords = 
    mapper.selectList(new LambdaQueryWrapper<ScenicSpotCoordinateControllerInfo>()
        .isNull(ScenicSpotCoordinateControllerInfo::getAddress)
        .eq(ScenicSpotCoordinateControllerInfo::getDeleted, 0));

for (ScenicSpotCoordinateControllerInfo info : nullAddressRecords) {
    String address = geocodeUtils.getAddressByCoordinate(
        info.getLongitude().doubleValue(),
        info.getLatitude().doubleValue()
    );
    info.setAddress(address);
    mapper.updateById(info);
}
```

---

## H5端address字段改造（已完成）

### 改造背景

H5端演出节目接口（列表和详情）需要返回address字段，该字段从坐标配置表（`scenic_spot_coordinate_info`）获取，来源于高德逆地理编码API。

### 改造范围

| 接口 | 状态 | 改造内容 |
|------|------|---------|
| 景点列表 (`getWorldWindowScenicSpot`) | ✅ 已实现 | 无需改造（已有批量查询逻辑） |
| 景点详情 (`worldWindowScenicSpotDetailData`) | ✅ 已实现 | 无需改造（已有单个查询逻辑） |
| 演出列表 (`getWindowTheWorldData`) | ✅ 本次改造完成 | 添加address字段逻辑 |
| 演出详情 (`windowTheWorldDetailData`) | ✅ 本次改造完成 | 添加address字段逻辑 |

### address字段特点

演出节目的数据结构特殊：

| 字段位置 | 说明 |
|---------|------|
| **外层address** | 代表演出节目整体地址，取下一场演出地点的address（nextTime对应地点） |
| **TimeData内层address** | 每个演出地点的独立地址（一个节目可在多个地点演出） |

### address字段获取逻辑

#### 决策确认

| 决策点 | 选择 |
|--------|------|
| **address为null时** | 直接返回null，不实时调用高德API（性能优先） |
| **外层address逻辑** | 取nextTime对应地点的address（next为null时fallback取第一个地点） |

#### 外层address获取规则

```
外层address = nextTime对应地点的address
如果nextTime为null → 取第一个performanceLocationIds的address
如果address为null → 设置为null（前端显示为空）
```

#### TimeData内层address获取规则

```
每个TimeData代表一个演出地点
TimeData.address = 该地点的坐标配置表address字段
如果address为null → 设置为null（前端显示为空）
```

### 改造代码位置

#### 演出列表接口改造

**文件**：`WindowTheWorldDataServiceImpl.java`

**改造位置1**：Line 244附近（TimeData内层address）

```java
// 在查询坐标配置后添加address设置
if (coordinates != null && !coordinates.isEmpty()) {
    ScenicSpotCoordinateRespVO coord = coordinates.get(0);
    timeData.setPerformanceLocation(locationAreaId);
    timeData.setPerformanceLocationValue(coord.getScenicSpotName());
    timeData.setLongitude(coord.getLongitude());
    timeData.setLatitude(coord.getLatitude());
    timeData.setAddress(coord.getAddress());  // 新增
}
```

**改造位置2**：Line 276附近（外层address - nextTime对应地点）

```java
if (coordinates != null && !coordinates.isEmpty()) {
    ScenicSpotCoordinateRespVO coord = coordinates.get(0);
    windowTheWorldDataRespVO.setPerformanceLocation(nextLocationId);
    windowTheWorldDataRespVO.setPerformanceLocationValue(coord.getScenicSpotName());
    windowTheWorldDataRespVO.setAddress(coord.getAddress());  // 新增
}
```

**改造位置3**：Line 289附近（外层address - fallback第一个地点）

```java
if (coordinates != null && !coordinates.isEmpty()) {
    ScenicSpotCoordinateRespVO coord = coordinates.get(0);
    windowTheWorldDataRespVO.setPerformanceLocation(firstLocationId);
    windowTheWorldDataRespVO.setPerformanceLocationValue(coord.getScenicSpotName());
    windowTheWorldDataRespVO.setAddress(coord.getAddress());  // 新增
}
```

#### 演出详情接口改造

**文件**：`WindowTheWorldDataServiceImpl.java`

**改造位置1**：Line 815附近（TimeData内层address）

```java
if (coordinates != null && !coordinates.isEmpty()) {
    ScenicSpotCoordinateRespVO coord = coordinates.get(0);
    timeData.setPerformanceLocation(locationAreaId);
    timeData.setPerformanceLocationValue(coord.getScenicSpotName());
    timeData.setLongitude(coord.getLongitude());
    timeData.setLatitude(coord.getLatitude());
    timeData.setAddress(coord.getAddress());  // 新增
}
```

**改造位置2**：Line 834附近（外层address - nextTime对应地点）

```java
if (coordinates != null && !coordinates.isEmpty()) {
    ScenicSpotCoordinateRespVO coord = coordinates.get(0);
    result.setPerformanceLocation(nextLocationId);
    result.setPerformanceLocationValue(coord.getScenicSpotName());
    result.setAddress(coord.getAddress());  // 新增
}
```

**改造位置3**：Line 847附近（外层address - fallback第一个地点）

```java
if (coordinates != null && !coordinates.isEmpty()) {
    ScenicSpotCoordinateRespVO coord = coordinates.get(0);
    result.setPerformanceLocation(firstLocationId);
    result.setPerformanceLocationValue(coord.getScenicSpotName());
    result.setAddress(coord.getAddress());  // 新增
}
```

### 改造后返回结构示例

#### 演出列表返回结构

```json
{
  "performanceId": 123,
  "performanceName": "哈卡战舞",
  "next": "09:00",
  "address": "广东省深圳市南山区深南大道",  // 外层：nextTime对应地点的address
  "performanceLocation": 10,
  "performanceLocationValue": "演出地点A",
  "timeData": [
    {
      "openTime": ["09:00", "14:00"],
      "next": "09:00",
      "performanceLocation": 10,
      "performanceLocationValue": "演出地点A",
      "longitude": 113.123,
      "latitude": 22.456,
      "address": "广东省深圳市南山区深南大道",  // 内层：该地点的address
      "distance": "0.50km",
      "walkTime": "6分钟"
    },
    {
      "openTime": ["16:00", "19:00"],
      "next": "16:00",
      "performanceLocation": 11,
      "performanceLocationValue": "演出地点B",
      "longitude": 113.234,
      "latitude": 22.567,
      "address": "广东省深圳市南山区世界之窗",  // 内层：该地点的address
      "distance": "1.20km",
      "walkTime": "15分钟"
    }
  ]
}
```

#### 演出详情返回结构

```json
{
  "id": 123,
  "performanceName": "哈卡战舞",
  "next": "09:00",
  "address": "广东省深圳市南山区深南大道",  // 外层：nextTime对应地点的address
  "performanceLocation": 10,
  "performanceLocationValue": "演出地点A",
  "timeData": [
    {
      "openTime": ["09:00", "14:00"],
      "next": "09:00",
      "performanceLocation": 10,
      "performanceLocationValue": "演出地点A",
      "longitude": 113.123,
      "latitude": 22.456,
      "address": "广东省深圳市南山区深南大道"  // 内层：该地点的address
    },
    {
      "openTime": ["16:00", "19:00"],
      "next": "16:00",
      "performanceLocation": 11,
      "performanceLocationValue": "演出地点B",
      "longitude": 113.234,
      "latitude": 22.567,
      "address": "广东省深圳市南山区世界之窗"  // 内层：该地点的address
    }
  ]
}
```

### 测试验证

#### 测试用例1：演出列表address字段

```bash
curl -X POST "http://localhost:8000/app-api/system/windowTheWorld/getWindowTheWorldData" \
  -H "Content-Type: application/json" \
  -H "tenant-id: 1" \
  -d '{"scenicType":1,"performanceType":99,"pageNo":1,"pageSize":10}'
```

**验证点**：
- 外层address字段是否存在
- TimeData内层address字段是否存在
- address是否为null（历史数据）或有具体地址（新数据）

#### 测试用例2：演出详情address字段

```bash
curl -X GET "http://localhost:8000/app-api/system/windowTheWorld/windowTheWorldDetailData?id=100&type=1" \
  -H "tenant-id: 1"
```

**验证点**：
- 外层address字段是否存在
- TimeData内层address字段是否存在
- address是否为null或有具体地址

### 修改文件汇总

| 文件 | 改造内容 |
|------|---------|
| `WindowTheWorldDataServiceImpl.java` | 演出列表+演出详情添加address字段逻辑（共6处修改） |

### 风险评估

| 风险点 | 影响程度 | 缓解措施 |
|--------|---------|---------|
| 历史数据address为null | 低 | 按决策直接返回null，前端显示为空 |
| performanceLocationIds为null | 低 | 判断为null时设置为空列表，不影响业务 |
| 坐标配置表数据缺失 | 低 | 使用if判断，避免空指针异常 |

---

## 所属区域字段非必填改造（已完成）

### 改造内容

将景点、游乐项目、服务设施的 `areaId`（所属区域）字段改为非必填，包括单条新增/编辑和批量导入。

#### 1. VO 层

三个模块的 `OpReqVO` 类中 `areaId` 字段均无 `@NotNull` 校验（已支持非必填）。

#### 2. 批量导入校验改造

移除 `validateExcelData()` 方法中对"所属区域"的必填校验：

| 模块 | Controller | 改造位置 |
|------|-----------|---------|
| 景点 | `ScenicSpotController.java` | Line 792（移除校验） |
| 游乐项目 | `AmusementProgramController.java` | Line 960（移除校验） |
| 服务设施 | `ShoppingFacilityController.java` | Line 798（移除校验） |

#### 3. 批量导入读取改造

处理 `areaId` 为空的情况，避免 `Integer.parseInt()` 报错：

```java
String areaIdStr = convertLabelToDictStringValue(PERFORMANCE_AREA_CONFIG, rowData.get("所属区域"));
if (areaIdStr != null && !areaIdStr.isEmpty()) {
    scenicSpotVO.setAreaId(Integer.parseInt(areaIdStr));
}
```

| 模块 | Controller | 改造位置 |
|------|-----------|---------|
| 景点 | `ScenicSpotController.java` | Line 759（scenicSpotFromDirectory方法） |
| 游乐项目 | `AmusementProgramController.java` | Line 920（批量导入读取） |
| 服务设施 | `ShoppingFacilityController.java` | Line 770（批量导入读取） |

#### 4. 数据库层面

三个模块的数据库表中 `area_id` 字段均无 NOT NULL 约束（已支持 null）。

#### 5. Flyway 迁移脚本

新增 `V6__area_id_optional.sql` 将所属区域改为非必填：

```sql
-- 将景点、游乐项目、服务设施的所属区域字段改为非必填

-- 景点基础信息表：所属区域改为非必填
ALTER TABLE public.scenic_spot_base_info ALTER COLUMN area_id DROP NOT NULL;

-- 游乐项目基础信息表：所属区域改为非必填
ALTER TABLE public.amusement_program_basic_info ALTER COLUMN area_id DROP NOT NULL;

-- 服务设施基础信息表：所属区域改为非必填
ALTER TABLE public.shopping_facility_basic_info ALTER COLUMN area_id DROP NOT NULL;

-- 坐标配置表：所属区域改为非必填
ALTER TABLE public.scenic_spot_coordinate_info ALTER COLUMN area_id DROP NOT NULL IF EXISTS;
```

### 改造后效果

| 模块 | 单条新增/编辑 | 批量导入 |
|------|-------------|---------|
| 景点 | `areaId` 非必填 ✅ | `areaId` 非必填 ✅ |
| 游乐项目 | `areaId` 非必填 ✅ | `areaId` 非必填 ✅ |
| 服务设施 | `areaId` 非必填 ✅ | `areaId` 非必填 ✅ |

---

## 服务设施H5模块改造（已完成）

### 改造内容

在 `getShoppingFacilAppList` 接口返回中新增 `openingStartTime` 和 `openingEndTime` 字段，参考 `getAmusementRidesDetail` 实现。

#### 1. VO 层新增字段

**ShoppingFacilAppRespVO.java** 新增字段：

```java
@Schema(description = "开放开始时间")
private String openingStartTime;

@Schema(description = "开放结束时间")
private String openingEndTime;
```

#### 2. ServiceImpl 层改造

**ShoppingFacilAppServiceImpl.java** 新增详情信息查询：

```java
// 查询详情信息获取开放时间
ShoppingFacilityDetailInfo shoppingFacilityDetailInfo = shoppingFacilityDetailInfoMapper.selectOne(
    new LambdaQueryWrapper<>(ShoppingFacilityDetailInfo.class)
        .eq(ShoppingFacilityDetailInfo::getShoppingId, shoppingFacilityBasicInfo.getShoppingId())
        .eq(ShoppingFacilityDetailInfo::getStatus, 1)
        .eq(ShoppingFacilityDetailInfo::getTenantId, Long.valueOf(tenantId)));

if (shoppingFacilityDetailInfo != null) {
    respVO.setOpeningStartTime(shoppingFacilityDetailInfo.getOpeningStartTime());
    respVO.setOpeningEndTime(shoppingFacilityDetailInfo.getOpeningEndTime());
}
```

### 改造后返回结构示例

```json
{
  "shoppingId": 100,
  "shoppingName": "餐厅A",
  "lat": "22.543",
  "lng": "113.234",
  "openingStartTime": "08:00",  // 新增
  "openingEndTime": "18:00",    // 新增
  "distance": "0.50km",
  "walkTime": "6分钟",
  "areaId": 1,
  "areaIdValue": "亚洲区",
  "smallThumUrl": "...",
  "operationalStatus": true
}
```

### 文件位置

- VO: `yudao-module-system/.../controller/app/shoppingFacilApp/vo/ShoppingFacilAppRespVO.java`
- ServiceImpl: `yudao-module-system/.../service/shoppingFacilApp/impl/ShoppingFacilAppServiceImpl.java`

---

## Flyway 迁移脚本版本历史

| 版本 | 脚本文件 | 说明 |
|------|---------|------|
| V1 | `V1__scenic_announcement.sql` | 景区公告表 |
| V2 | `V2__checkin_recommend.sql` | 打卡推荐表 |
| V3 | `V3__travel_route_tables.sql` | 游览路线表 |
| V4 | `V4__cacel_not_null_statement.sql` | 取消演出节目部分字段必填约束 |
| V5 | `V5__scenic_spot_coordinate_tenant_refactor.sql` | 坐标配置表多租户改造 + 演出节目地点字段 |
| V5.1 | `V5.1__add_operation_status.sql` | 添加运营状态字段 |
| V6 | `V6__area_id_optional.sql` | 所属区域改为非必填（新增） |
| V7 | `V7__add_address_to_coordinate.sql` | 坐标配置表添加address字段（高德逆地理编码） |
| V8 | `V8__add_service_facility_type.sql` | 服务设施表添加service_facility_type字段 |
| V9 | `V9__sightseeing_car_route.sql` | 观光车路线表 |
| V10 | `V10__sightseeing_car_vehicle.sql` | 观光车车辆表 + 车辆文件信息表 |
| V11 | `V11__expand_announcement_content.sql` | 公告内容扩容 VARCHAR(30)→VARCHAR(1000) |
| V12 | `V12__add_performance_time.sql` | 演出节目基础表新增 `performance_time` 字段 |
| V13 | `V13__hand_drawn_path_network.sql` | 手绘地图路网表（节点表 + 边表） |
| V14 | `V14__ai_module_tables.sql` | AI 大模型模块 14 张表 + 12 个序列 |
| V15 | `V15__register_quartz_jobs.sql` | 注册腾讯文档相关 Quartz 任务（游乐项目同步 + Token 监控） |
| V16 | `V16__announcement_sub_type.sql` | 公告子类型字段 |
| V17 | `V17__register_oss_cleanup_job.sql` | 注册 OSS 文件清理 Quartz 任务（每天凌晨 3:00，保留 3 天） |
| V18 | `V18__security_fixes.sql` | 安全修复（关闭用户注册 + 轮换 OAuth2 default client 密钥 + 隐藏短信管理菜单） |
| V19 | `V19__track_visit_log.sql` | 访问埋点流水表（H5 首页访问记录，多租户隔离） |
| V20 | `V20__register_performance_schedule_sync_job.sql` | 注册演出时间表腾讯文档同步 Quartz 任务（每日覆盖模式，8:05-21:50 每15分钟） |
| V21 | `V21__register_self_shop_sync_job.sql` | 注册自营商店营业时间腾讯文档同步 Quartz 任务（id=41，8:00-22:55 每5分钟） |
| V22 | `V22__tencent_docs_sync_permission.sql` | 腾讯文档同步手机端 /tencent-sync 页面权限（隐藏菜单+3按钮+角色授权+125租户套餐；幂等：tencentDocs:sync:performance 存在则跳过） |
| V23 | `V23__add_spt_external_item_columns.sql` | 沙坡头游乐项目新增三方状态同步字段（external_item_code/external_operational_status） |
| V24 | `V24__register_spt_status_sync_job.sql` | 注册沙坡头游乐项目三方状态同步 Quartz 任务（scenicItemStatusSyncJob，id=42，0 0/5 8-20） |
| V25 | `V25__short_code_module.sql` | 短码跳转模块（全局表 short_code 无 tenant_id + 条件唯一索引 + 菜单/4按钮，不自动授权不加入租户套餐） |
| V26 | `V26__add_catering_program_tables.sql` | 餐饮管理模块初始化（3主表镜像amusement + 字典 h5_index_type_config value=1255 + 菜单 + 125角色授权） |
| V27 | `V27__promo_relation.sql` | 游乐项目优惠券/购票套餐绑定关系表 promo_relation（仅存运营配置，三方明细存 Redis 不落库） |
| V28 | `V28__catering_opening_time_slots.sql` | 餐饮开放时间段 JSON 列 opening_time_slots（仅世界之窗125，如 `[{"start":"09:00","end":"11:30"}]`） |
| V29 | `V29__shopping_facility_is_fee_and_shop_goods.sql` | 购物设施加 is_fee（存量默认0）+ 购物设施商品表 shop_goods |
| V30 | `V30__shop_manage_tables.sql` | 商店管理独立建表（shop_manage_info/detail/file，与购物设施/自营商店完全隔离） |
| V31 | `V31__shop_manage_goods.sql` | 商店管理商品展示表 shop_manage_goods（覆盖式保存） |
| V32 | `V32__catering_phone.sql` | 餐饮基础信息新增联系电话 catering_phone（非必填） |
| V33 | `V33__catering_goods.sql` | 餐饮菜品展示表 catering_goods（镜像 shop_manage_goods，覆盖式保存） |
| V34 | `V34__add_shh_scenic_type_dict.sql` | 松花湖景区类型字典（scenicType=8 → 租户132-松花湖；幂等兜底，dump恢复新环境不缺） |
| V35 | `V35__operation_info.sql` | 运营信息模块（system_operation_day_info/activity/holiday 3表 + 法定节假日同步Job operationHolidaySyncJob + 菜单注释待部署确认） |
| V36 | `V36__create_theme_activity_tables.sql` | 主题活动建表（合并原V37补字段/V38删is_fee/V39坐标回填为最终结构；坐标回填用标准算法 radLat取原始纬度） |
| V37 | `V37__track_visit_log_page_type_and_relax_detian_fields.sql` | 访问埋点加 page_type（1=景区导览 2=运营时间 3=园区活动；SMALLINT NOT NULL DEFAULT 1；无索引）+ 德天非必填放开 3 字段 NOT NULL（is_fee/shopping_introduction/visitor_notice；合并原 V38，两笔均未上生产） |

## 运营状态字段改造

### 改造概述

在景点、项目、设施三个业务模块中新增**运营状态字段**（`operational_status`），用于标识景点/项目/设施是否处于运营状态。

### 改造时间线

| 日期 | 提交ID | 改造内容 |
|------|--------|----------|
| 2026-04-14 | 9146da0c | 数据库迁移脚本优化：删除 V5.2 脚本，在 V5.1 中添加 IF NOT EXISTS 判断 |
| 2026-04-16 | 6a63f884 | H5端添加运营字段返回和过滤条件，B端批量导入添加运营字段 |
| 2026-04-16 | 1b91a9f3 | 修复文件错误（格式调整） |
| 2026-04-16 | f5d037aa | 世界之窗H5端添加运营字段 |
| 2026-04-16 | 88289e85 | 世界之窗H5端添加运营字段-添加不为空判断 |
| 2026-04-17 | a891a698 | 去掉查询过滤运营状态，景点详情添加运营返回 |
| 2026-04-17 | ed77602b | 新增接口和更新接口需要添加运营字段 |
| 2026-04-20 | c45c3aed | 景点查询添加运营字段返回 |
| 2026-04-21 | aaee6dac | 批量导入时需要转换运营状态字段 |
| 2026-04-23 | 2760693d | 批量导出时加上运营字段，新增运营状态枚举 |
| 2026-09-15 | - | H5「查询附近」重新按运营状态过滤：景点/游乐/服务设施仅返回运营中；演出节目按"当前有排期"过滤（详见 `## H5「查询附近」运营状态过滤改造`） |

### 数据库改造

#### 迁移脚本

**文件位置**：`yudao-server/src/main/resources/db/migration/V5.1__add_operation_status.sql`

```sql
ALTER TABLE public.scenic_spot_base_info
    ADD COLUMN IF NOT EXISTS operational_status bool DEFAULT true NOT NULL;

ALTER TABLE public.amusement_program_basic_info
    ADD COLUMN IF NOT EXISTS operational_status bool DEFAULT true NOT NULL;

ALTER TABLE public.shopping_facility_basic_info
    ADD COLUMN IF NOT EXISTS operational_status bool DEFAULT true NOT NULL;

COMMENT ON COLUMN public.scenic_spot_base_info.operational_status IS 'Operation status: false=Suspended, true=Operating';
COMMENT ON COLUMN public.amusement_program_basic_info.operational_status IS 'Operation status: false=Suspended, true=Operating';
COMMENT ON COLUMN public.shopping_facility_basic_info.operational_status IS 'Operation status: false=Suspended, true=Operating';
```

#### 字段说明

| 表名 | 字段名 | 类型 | 默认值 | 说明 |
|------|--------|------|--------|------|
| `scenic_spot_base_info` | `operational_status` | `bool` | `true` | 运营状态：false=暂停运营，true=运营中 |
| `amusement_program_basic_info` | `operational_status` | `bool` | `true` | 运营状态：false=暂停运营，true=运营中 |
| `shopping_facility_basic_info` | `operational_status` | `bool` | `true` | 运营状态：false=暂停运营，true=运营中 |

### 代码改造

#### 1. 新增运营状态枚举

**文件位置**：`yudao-module-system/src/main/java/cn/iocoder/yudao/module/system/enums/common/OperationalStatusEnum.java`

```java
@Getter
@AllArgsConstructor
public enum OperationalStatusEnum {
    RUNNING(true, "运营中"),
    SUSPENDED(false, "暂停运营");

    private final Boolean status;
    private final String statusValue;
}
```

#### 2. B端 Controller 改造

##### 景点模块（ScenicSpotController）

- **新增接口/更新接口**：添加 `operationalStatus` 字段处理
- **批量导出**：在导出 Excel 时添加"运营状态"列，使用枚举转换
- **查询接口**：返回运营状态字段

##### 游乐项目模块（AmusementProgramController）

- **批量导入**：添加运营状态字段转换逻辑
- **批量导出**：在导出 Excel 时添加"运营状态"列

##### 服务设施模块（ShoppingFacilityController）

- **批量导入**：添加运营状态字段转换逻辑
- **批量导出**：在导出 Excel 时添加"运营状态"列

#### 3. H5端改造

##### 世界之窗H5端（WindowTheWorldDataServiceImpl）

- **景点/项目/设施列表接口**：添加运营状态字段返回
- **详情接口**：添加运营状态字段返回
- **过滤逻辑**：初期添加了运营状态过滤条件，后续移除；2026-09 起「查询附近」接口重新按运营状态过滤（详见 `## H5「查询附近」运营状态过滤改造`）

##### 游乐项目H5端（AmusementRidesServiceImpl）

- **列表接口**：添加运营状态字段返回
- **详情接口**：添加运营状态字段返回

##### 服务设施H5端（ShoppingFacilAppServiceImpl）

- **列表接口**：添加运营状态字段返回
- **详情接口**：添加运营状态字段返回

#### 4. Service 层改造

##### ScenicSpotServiceImpl

- **查询方法**：添加运营状态字段返回
- **新增/更新方法**：添加运营状态字段处理

##### AmusementProgramServiceImpl

- **新增/更新方法**：添加运营状态字段处理

##### ShoppingFacilityServiceImpl

- **新增/更新方法**：添加运营状态字段处理

#### 5. VO 改造

##### B端 VO

- `ScenicSpotOpReqVO`：添加 `operationalStatus` 字段
- `AmusementProgramOpReqVO`：添加 `operationalStatus` 字段
- `ShoppingFacilityOpReqVO`：添加 `operationalStatus` 字段
- `ScenicSpotOpRespVo`：添加 `operationalStatus` 字段

##### H5端 VO

- `AmusementRidesRespVO`：添加运营状态字段
- `AmusementRidesDetailRespVO`：添加运营状态字段
- `ShoppingFacilAppRespVO`：添加运营状态字段
- `ShoppingFacilAppDetailRespVO`：添加运营状态字段
- `WorldWindowScenicSpotRespVO`：添加运营状态字段
- `WorldWindowScenicSpotDetailDataRespVO`：添加运营状态字段

### 业务逻辑

#### 批量导入逻辑

在批量导入 Excel 时，运营状态字段需要从字符串转换为布尔值：

- "运营中" → `true`
- "暂停运营" → `false`

#### 批量导出逻辑

在批量导出 Excel 时，运营状态字段需要从布尔值转换为字符串：

- `true` → "运营中"
- `false` → "暂停运营"

#### 查询逻辑

- **列表查询**：返回运营状态字段
- **详情查询**：返回运营状态字段
- **过滤逻辑**：根据需求调整，初期有过滤，后续移除；2026-09 起 H5「查询附近」按运营状态过滤（景点/游乐/服务设施按 `operational_status`，演出节目按当日排班）

### 改造影响范围

#### 数据库

- 3张表新增字段：`scenic_spot_base_info`、`amusement_program_basic_info`、`shopping_facility_basic_info`

#### 后端代码

- Controller 层：3个模块的 Controller
- Service 层：3个模块的 Service
- VO 层：6个 B端 VO + 6个 H5端 VO
- 枚举类：新增 `OperationalStatusEnum`

#### 前端影响

- B端管理界面：需要添加运营状态字段录入和展示
- H5端展示界面：需要展示运营状态

### 注意事项

1. **默认值**：所有表的新增字段默认值为 `true`（运营中）
2. **幂等性**：数据库迁移脚本使用 `IF NOT EXISTS` 确保幂等性
3. **枚举转换**：批量导入/导出时需要使用枚举进行字符串和布尔值的转换
4. **过滤逻辑**：根据业务需求调整是否在查询时过滤运营状态

---

## H5「查询附近」运营状态过滤改造（已完成）

### 改造背景

H5「查询附近」接口原先会把**停止运营**的景点/游乐/服务设施、以及**当日已无场次**的演出节目一并返回。
本次要求：停止运营的数据不返回；演出节目只返回“当前有排期”的。

### 涉及接口

| 接口 | 路径 | 说明 |
|------|------|------|
| 附近数据列表 | `POST /app-api/system/windowTheWorldData/getDataNearWorldWindow` | 聚合演出/景点/游乐/服务设施四类数据 |
| 详情页附近 | `POST /app-api/system/windowTheWorldData/dataNearWorldWindowDetail` | 内部复用 `getDataNearWorldWindow`（按距离排序后取前 3） |

**核心方法**：`WindowTheWorldDataServiceImpl#getDataNearWorldWindow`
**文件**：`yudao-module-system/src/main/java/cn/iocoder/yudao/module/system/service/sjzc/impl/WindowTheWorldDataServiceImpl.java`

### 改造内容

#### 1. 景点 / 游乐 / 服务设施：按 operational_status 过滤

三段查询各新增 .eq(...OperationalStatus, true)，只查运营中的数据：

| 数据 | 表 | 新增条件 |
|------|----|---------|
| 景点 | `scenic_spot_base_info` | .eq(ScenicSpotBaseInfo::getOperationalStatus, true) |
| 游乐项目 | `amusement_program_basic_info` | .eq(AmusementProgramBasicInfo::getOperationalStatus, true) |
| 服务设施 | `shopping_facility_basic_info` | .eq(ShoppingFacilityBasicInfo::getOperationalStatus, true) |

说明：该字段为 bool DEFAULT true NOT NULL，故 .eq(..., true) 等价于“排除暂停运营”，无 NULL 边界风险。
演出节目表 performance_program_basic_info **没有**该字段，改用下面的“当日运营时间”口径。

#### 2. 演出节目：只返回“还有尚未开演场次”的

演出节目无运营状态字段，其运营状态由**当日排班**决定。

getDataNearWorldWindow 演出节目段的两个标记：

| 标记 | 含义 |
|------|------|
| operatingToday | 存在生效时间表且命中当日排班（isDateValidForPerformance） |
| hasUpcomingSchedule | 存在“尚未开演”场次（开演时间晚于当前时间） |

判定方法 hasUpcomingPerformance(List<PerformanceScheduleDetail>, Date)：

```java
LocalTime now = currentDate.toInstant().atZone(ZoneId.systemDefault()).toLocalTime();
for (PerformanceScheduleDetail detail : scheduleDetails) {   // 外层：每个演出地点一条明细
    if (detail == null || !isDateValidForPerformance(detail, currentDate)) continue;
    for (String timeStr : getPerformanceTimes(detail)) {     // 内层：该地点的全部时间段
        LocalTime start = LocalTime.parse(timeStr.trim());
        if (start.isAfter(now)) return true;                 // 任一场次尚未开演 → 当前还有排期
    }
}
return false;
```

过滤收口（坐标回填之前，被过滤节目不会再走坐标/距离查询；沙坡头 130 跳过）：

```java
if (!skipPerformanceScheduleFilter && (!operatingToday || !hasUpcomingSchedule)) {
    continue;   // 不返回
}
```

**“还有尚未开演场次” = 存在开演时间 > 当前时间的场次**（演出时长不再参与过滤）：

| 情况 | 是否返回 |
|------|---------|
| 当天无排期 / 无生效时间表 | ❌ 不返回 |
| 当天有排期，但所有场次均已开演（含正在演出中、刚刚结束） | ❌ 不返回 |
| 正在演出中（开演 ≤ 当前 < 开演 + 时长）且之后无场次 | ❌ 不返回 |
| 今天有排期、尚未开演 | ✅ 返回 |
| 15:00 场次刚结束，但 19:00 还有一场 | ✅ 返回 |
| 15:00 场次正在演出中，但 19:00 还有一场 | ✅ 返回（仍存在尚未开演场次） |

#### 3. 兼容两种排班形态

hasUpcomingPerformance 与响应构建循环均对 scheduleDetailList **全量遍历**，覆盖：

| 情况 | 数据形态 | 处理 |
|------|---------|------|
| 一节目、一地点、多时间段 | 同一 detail 行内多个时间字段（含逗号分隔多场次），或同地点多条 detail 行 | 外层遍历全部明细，内层展开全部时间段 |
| 一节目、多地点、每地点多时间段 | 多条 detail 行，各带 performance_location_area 与各自时间字段/时长 | 外层遍历全部地点，内层展开该地点全部时间段 |

任一（地点 × 时间段）尚未开演即返回该节目，不会因“只取第一条明细/第一个时间”漏判。

### 边界与约定

1. **演出时长不再参与过滤**：是否需要返回只看“是否存在开演时间 > 当前时间的场次”，performance_duration 是否为空不影响判定结果。
2. **返回内容维持现状**：openTime、节目地点/经纬度等取值逻辑未改动（多条明细时仍取最后一条 / nextTime 对应地点）。
3. **现有限制**：取的是 performanceScheduleList.getFirst()（第一条生效时间表）下的明细；若同景区存在多张并存的生效时间表，只看第一条。

### 修改文件汇总

| 文件 | 改造内容 |
|------|---------|
| WindowTheWorldDataServiceImpl.java | getDataNearWorldWindow：景点/游乐/服务设施加 operationalStatus=true；新增 hasUpcomingPerformance，仅返回“还有尚未开演场次”的演出节目 |

### 补充：沙坡头（130）演出节目跳过排班过滤

**背景**：沙坡头（tenant_id=130）无演出排班数据（performance_schedule 为空），上述“当前有排期”过滤会把沙坡头演出节目 100% 过滤，导致「查询附近」只剩景点/游乐/服务设施三类。

**改造**：getDataNearWorldWindow 新增 skipPerformanceScheduleFilter 开关（ScenicTenantConstants.SHAPOTOU_TENANT_ID），口径对齐 buildShapotouWindowTheWorldData。

| 环节 | 沙坡头（130） | 世界之窗（125） |
|------|--------------|----------------|
| 生效时间表查询 | 跳过（直接置空 Collections.emptyList()） | 正常查询并取第一条 |
| 排期过滤 operatingToday / hasUpcomingSchedule | 跳过，演出节目照常返回 | 保留“还有尚未开演场次”过滤 |
| openTime / next | 无排班：openTime 置空数组、next 为 null | 由排班明细构建 |
| 演出地点/坐标 | 优先取 performanceLocationIds 中首个带经纬度的坐标（GCJ-02 直通），坐标表无数据时退回节目自身坐标 | nextTime 对应地点，兜底 performanceLocationIds.get(0) |
| 距离/步行时间 | 口径不变（墨卡托近似距离 / 0.084 km/min） | 同左 |

**影响范围**：世界之窗（125）逻辑零改动；详情页附近 dataNearWorldWindowDetail 复用该方法，沙坡头同样会包含演出节目。

---

## 游乐项目H5等待时间排序改造（已完成）

### 改造背景

`getAmusementRidesList` 接口按等待时间排序（sortType=3）时，需要将暂停运营（operationalStatus=false）的数据排在后面，运营中的数据优先展示。

### 改造位置

**文件**：`yudao-module-system/src/main/java/cn/iocoder/yudao/module/system/service/amusementRides/impl/AmusementRidesServiceImpl.java`

**代码行**：第202-233行

### 改造前排序逻辑

```java
if (reqVO.getSortType() == 3) {
    // 根据等待时间排序
    for (AmusementRidesRespVO vo : respListDate) {
        if (vo.getWaitingTime() == null) {
            vo.setWaitingTime(0);
        }
    }
    if (reqVO.getSortOrder() != null && reqVO.getSortOrder() == 2) {
        respListDate.sort((vo1, vo2) -> vo2.getWaitingTime().compareTo(vo1.getWaitingTime()));
    } else {
        respListDate.sort(Comparator.comparingInt(AmusementRidesRespVO::getWaitingTime));
    }
}
```

### 改造后排序逻辑

```java
if (reqVO.getSortType() == 3) {
    // 根据等待时间排序，暂停运营的数据排在后面
    for (AmusementRidesRespVO vo : respListDate) {
        if (vo.getWaitingTime() == null) {
            vo.setWaitingTime(0);
        }
    }
    if (reqVO.getSortOrder() != null && reqVO.getSortOrder() == 2) {
        // 倒序：运营中按等待时间长在前，暂停运营在最后
        respListDate.sort((vo1, vo2) -> {
            boolean status1 = Boolean.TRUE.equals(vo1.getOperationalStatus());
            boolean status2 = Boolean.TRUE.equals(vo2.getOperationalStatus());
            if (status1 != status2) {
                return status1 ? -1 : 1;
            }
            return vo2.getWaitingTime().compareTo(vo1.getWaitingTime());
        });
    } else {
        // 正序：运营中按等待时间短在前，暂停运营在最后
        respListDate.sort((vo1, vo2) -> {
            boolean status1 = Boolean.TRUE.equals(vo1.getOperationalStatus());
            boolean status2 = Boolean.TRUE.equals(vo2.getOperationalStatus());
            if (status1 != status2) {
                return status1 ? -1 : 1;
            }
            return vo1.getWaitingTime().compareTo(vo2.getWaitingTime());
        });
    }
}
```

### 排序逻辑说明

| 排序规则 | 说明 |
|---------|------|
| 第一优先级 | operationalStatus=true（运营中）排在前面，false（暂停）排在后面 |
| 第二优先级 | 同运营状态下，按等待时间排序 |

### 排序效果示例

| 项目 | operationalStatus | waitingTime | 正序位置 | 倒序位置 |
|------|------------------|-------------|---------|---------|
| 项目A | true（运营中） | 10分钟 | 第1 | 第2 |
| 项目B | true（运营中） | 30分钟 | 第2 | 第1 |
| 项目C | false（暂停） | 5分钟 | 第3（最后） | 第3（最后） |
| 项目D | false（暂停） | 20分钟 | 第4（最后） | 第4（最后） |

---

## H5 Redis 缓存模块

### 概述

为 H5 端接口集成 Redis 缓存，实现：
- **防穿透**：空值缓存，避免频繁查询不存在数据
- **防击穿**：分布式锁，避免热点数据并发查询
- **防雪崩**：随机过期偏移，避免缓存同时失效
- **双写一致性**：B端增删改后清除缓存，保证数据一致

### 核心设计

| 问题 | 解决方案 | 实现方式 |
|------|---------|---------|
| **防穿透** | 空值缓存 | `NULL_PLACEHOLDER` 占位符，过期 5 分钟 |
| **防击穿** | 分布式锁 | Lock4j，获取锁后二次检查缓存 |
| **防雪崩** | 随机过期偏移 | 基础过期时间 ±10分钟随机偏移 |
| **双写一致性** | Cache-Aside | B端增删改后调用 `evictAll()` 清除缓存 |

### 缓存组件结构

```
yudao-module-system/.../dal/redis/
├── RedisKeyConstants.java          # H5 缓存 Key 常量
├── h5/
│   ├── H5CacheConstants.java       # 缓存常量（空值、过期时间）
│   ├── H5CacheUtils.java           # 缓存工具类（参数Hash、随机过期）
│   ├── BaseH5CacheDAO.java         # 缓存基础操作类（Redis 操作封装）
│   ├── amusement/
│   │   └── AmusementRidesCacheDAO.java      # 游乐项目缓存
│   ├── shopping/
│   │   └── ShoppingFacilAppCacheDAO.java    # 服务设施缓存
│   ├── performance/
│   │   └── PerformanceProgramCacheDAO.java  # 演出节目缓存
│   ├── scenicspot/
│   │   └── ScenicSpotCacheDAO.java          # 景点缓存
│   ├── announcement/
│   │   └── AnnouncementCacheDAO.java        # 公告缓存
│   ├── dict/
│   │   └── DictDataCacheDAO.java            # 字典缓存
│   └── kedn/
│       └── KednCacheDAO.java                # 库尔德宁第三方接口缓存（死代码：全仓无引用，Kedn 三个接口实际直查 DB）
```

### 缓存过期时间配置

| 数据类型 | 础过期时间 | 随机偏移 |
|---------|-------------|---------|
| 详情缓存 | 1 小时 | ±10 分钟 |
| 列表缓存 | 30 分钟 | ±5 分钟 |
| 公告缓存 | 10 分钟 | 无偏移 |
| 字典缓存 | 2 小时 | 无偏移 |
| 第三方接口 | 30 分钟 | 无偏移 |
| 空值缓存 | 5 分钟 | 无偏移 |

### Redis Key 格式

| 模块 | Key 格式 | 示例 |
|------|---------|------|
| 游乐项目详情 | `h5_amusement_detail:{tenantId}:{amusementId}:{type}` | `h5_amusement_detail:127:10001:1` |
| 服务设施详情 | `h5_shopping_detail:{tenantId}:{shoppingId}:{type}` | `h5_shopping_detail:127:20001:1` |
| 演出节目详情 | `h5_performance_detail:{tenantId}:{performanceId}:{type}` | `h5_performance_detail:127:30001:1` |
| 景点详情 | `h5_scenic_spot_detail:{tenantId}:{spotId}:{type}` | `h5_scenic_spot_detail:127:40001:1` |
| 公告生效 | `h5_announcement_active:{tenantId}:{platformType}` | `h5_announcement_active:127:1` |
| 字典数据 | `h5_dict_data:{tenantId}:{dictType}[:{status}[:{cssClass}]]`（H5 请求无租户上下文，租户段为 `null`） | `h5_dict_data:null:h5_index_type_config:1:1` |
| 库尔德宁公告/路线/打卡 | KednCacheDAO 定义的 `kedn_*:{scenicSpotId}` 为**死代码**（无调用方，实际不产生这些键） | — |

### Service 改造汇总

#### B端 Service（增删改后清除缓存）

> **evict 租户来源**：统一用 `H5CacheUtils.resolveEvictTenantId(loginUser)` 解析——优先取 `TenantContextHolder`（直登=登录租户；visit-tenant 切换=被访问租户，与 MyBatis 实际写入租户同源）；上下文为空（Quartz Job 线程）时回退 `LoginUser.getTenantId()`。
>
> **字典必须跨租户清**：`system_dict_data` 为全局表（无 tenant_id 列），且 H5 请求无租户上下文（读键租户段为 `null`）、B 端写入带登录租户，读/清键的租户段会错位。`evictDictData` 按 `h5_dict_data:*:{dictType}` 与 `h5_dict_data:*:{dictType}:*` 两条模式跨租户清除所有租户段的键变体（tenantId 参数仅为兼容签名保留）。

| Service | 改造内容 |
|---------|---------|
| AmusementProgramServiceImpl | add/update/delete → `evictAll(resolveEvictTenantId(loginUser))` |
| ShoppingFacilityServiceImpl | update/delete → `evictAll(resolveEvictTenantId(loginUser))` |
| PerformanceProgramServiceImpl | add/update/delete → `evictPerformanceH5CacheAfterCommit(resolveEvictTenantId(loginUser))`（事务提交后执行） |
| PerformanceScheduleServiceImpl | 保存/启停/归档/删除/Excel导入/腾讯文档同步落库 → `evictPerformanceH5CacheAfterCommit(resolveEvictTenantId(user))` |
| ScenicSpotServiceImpl | add/update/delete → `evictAll(resolveEvictTenantId(loginUser))` |
| AnnouncementServiceImpl | create/update/delete/updateStatus → `evictActiveAnnouncement(tenantId, platformType)`（tenantId 取 TenantContextHolder） |
| DictDataServiceImpl | create/update/delete → `evictDictData(tenantId, dictType)`（跨租户模式清除） |

#### H5 Service（查询时读取缓存）

| Service | 改造内容 |
|---------|---------|
| AmusementRidesServiceImpl | `getAmusementRidesDetail` → `getDetail()` |
| ShoppingFacilAppServiceImpl | `getShoppingFacilAppDetail` → `getDetail()` |
| WindowTheWorldDataServiceImpl | `windowTheWorldDetailData` → `getDetail()` |
| WindowTheWorldDataServiceImpl | `worldWindowScenicSpotDetailData` → `getDetail()` |
| AnnouncementServiceImpl | `getActiveAnnouncement` → `getActiveAnnouncement()` |
| KednAppServiceImpl | `getAnnouncementData` / `getRouteManagementData` / `getCheckInData` 直查 DB（未接缓存；KednCacheDAO 为死代码） |

### CacheDAO 使用示例

```java
// 1. 注入 CacheDAO
@Autowired
private AmusementRidesCacheDAO amusementRidesCacheDAO;

// 2. H5 查询详情（缓存框架自动处理防穿透、防击穿）
@Override
public AmusementRidesDetailRespVO getAmusementRidesDetail(Integer id, Integer type) {
    String tenantId = getScenicTypeFirstPart(type);
    return amusementRidesCacheDAO.getDetail(
        Long.valueOf(tenantId),
        id,
        type,
        () -> queryAmusementRidesDetailFromDb(id, type)  // dbSupplier
    );
}

// 3. B端增删改后清除缓存
@Override
public CommonResult<String> updateAmusementProgram(...) {
    // 更新数据库
    ...
    
    // 删除 H5 缓存（租户解析：上下文优先，LoginUser 兜底）
    amusementRidesCacheDAO.evictAll(H5CacheUtils.resolveEvictTenantId(loginUser));
    
    return success("更新成功");
}
```

### Resilience4j 配置

**依赖配置**：只引入 `resilience4j-circuitbreaker`（熔断器），避免与项目已有的 RateLimiter 冲突。

```xml
<!-- yudao-dependencies/pom.xml -->
<dependency>
    <groupId>io.github.resilience4j</groupId>
    <artifactId>resilience4j-circuitbreaker</artifactId>
    <version>2.2.0</version>
</dependency>

<!-- yudao-module-system/pom.xml -->
<dependency>
    <groupId>io.github.resilience4j</groupId>
    <artifactId>resilience4j-circuitbreaker</artifactId>
</dependency>
```

**注意**：
- 移除了 `resilience4j-spring-boot3` 和 `resilience4j-timelimiter`
- 避免 RateLimiter 自动配置与项目 `YudaoRateLimiterConfiguration` 冲突

### 测试验证方法

| 测试场景 | 验证方法 |
|---------|---------|
| **详情缓存生效** | 查询同一 ID 多次，验证响应时间下降（首次查询耗时，后续快速响应） |
| **空值防穿透** | 查询不存在 ID，验证不重复查数据库（日志只显示一次 DB 查询） |
| **随机过期防雪崩** | 观察缓存 Key 的 TTL 分布，验证过期时间有 ±10 分钟偏移 |
| **分布式锁防击穿** | 并发请求同一热点数据，验证只有一次 DB 查询（日志无重复查询） |
| **双写一致性** | B端修改数据后，H5 端立即查询，验证返回最新数据（缓存已清除） |
| **缓存清除** | B端增删改操作后，检查 Redis 中对应 Key 是否已删除 |

**验证命令示例**：

```bash
# 1. 查看缓存 Key 是否存在
redis-cli keys "h5_amusement_detail:127:*"

# 2. 查看缓存 TTL（验证随机过期）
redis-cli ttl "h5_amusement_detail:127:10001:1"

# 3. 查看空值缓存
redis-cli get "h5_amusement_detail:127:99999:1"
# 应返回 "NULL_PLACEHOLDER"

# 4. B端修改后验证缓存清除
# 先查询缓存，执行 B端修改，再查询缓存（应不存在）
```

### 文件位置

- **缓存组件**：`yudao-module-system/src/main/java/cn/iocoder/yudao/module/system/dal/redis/h5/`
- **Redis Key 常量**：`yudao-module-system/src/main/java/cn/iocoder/yudao/module/system/dal/redis/RedisKeyConstants.java`
- **依赖配置**：`yudao-dependencies/pom.xml`、`yudao-module-system/pom.xml`

### 修改文件汇总

| 文件 | 修改内容 |
|------|---------|
| `yudao-dependencies/pom.xml` | 新增 `resilience4j-circuitbreaker` 依赖 |
| `yudao-module-system/pom.xml` | 引入 Resilience4j 熔断器依赖 |
| `RedisKeyConstants.java` | 新增 H5 缓存 Key 常量 |
| `H5CacheConstants.java` | 缓存常量（空值、过期时间） |
| `H5CacheUtils.java` | 缓存工具类 |
| `BaseH5CacheDAO.java` | 缓存基础操作类 |
| 7 个 CacheDAO | 各模块缓存实现 |
| B端 Service（6个） | 增删改后清除缓存 |
| H5 Service（5个） | 查询时读取缓存 |

---

## GeocodeUtils 工具类（高德逆地理编码）

### 概述

`GeocodeUtils` 是一个高德地图逆地理编码工具类，用于根据经纬度获取地址字符串。

**主要功能**：
- 输入经纬度（高德坐标系GCJ-02）
- 返回地址字符串（如"广东省深圳市南山区深南大道")
- Redis缓存支持，避免重复API调用
- 异常处理完善，失败返回"未知地址"

**调用场景**：B端管理后台

**工具类位置**：`yudao-module-system/src/main/java/cn/iocoder/yudao/module/system/util/geocode/GeocodeUtils.java`

### 配置说明

#### application.yaml 配置项

```yaml
yudao:
  geocode:
    amap-key: ${AMAP_KEY:}           # 高德地图API Key（建议通过环境变量配置）
    regeo-url: https://restapi.amap.com/v3/geocode/regeo  # 逆地理编码API地址
    cache-expire-seconds: 86400      # Redis缓存过期时间（24小时）
    default-address: 未知地址          # API调用失败时的默认返回值
```

#### application-local.yaml 配置

```yaml
yudao:
  geocode:
    amap-key: adf11581478d2ae3397fbb35ddc30067  # 本地环境高德地图API Key
```

### 使用示例

#### 在Service中调用

```java
@Service
public class ScenicSpotServiceImpl {
    
    @Autowired
    private GeocodeUtils geocodeUtils;
    
    public void saveBasicInfo(ScenicSpotOpReqVO reqVO) {
        // 根据经纬度自动填充地址
        if (reqVO.getLongitude() != null && reqVO.getLatitude() != null) {
            String address = geocodeUtils.getAddressByCoordinate(
                reqVO.getLongitude(), 
                reqVO.getLatitude()
            );
            scenicSpot.setAddress(address);
        }
        
        // 继续保存逻辑...
    }
}
```

#### 测试示例

```java
@SpringBootTest
public class GeocodeTest {
    @Autowired
    private GeocodeUtils geocodeUtils;
    
    public void test() {
        // 测试深圳市南山区地址
        String address = geocodeUtils.getAddressByCoordinate(113.1234567, 22.4567890);
        System.out.println(address);  // 输出：广东省深圳市南山区深南大道
        
        // 测试北京市地址（直辖市）
        String address2 = geocodeUtils.getAddressByCoordinate(116.1234567, 39.4567890);
        System.out.println(address2);  // 输出：北京市朝阳区xxx街道
    }
}
```

### 核心方法

```java
/**
 * 根据经纬度获取地址字符串
 * 
 * @param longitude 经度（高德坐标系，GCJ-02）
 * @param latitude 纬度（高德坐标系，GCJ-02）
 * @return 地址字符串，如"广东省深圳市南山区深南大道"；失败时返回默认值"未知地址"
 */
public String getAddressByCoordinate(Double longitude, Double latitude)
```

### 技术特点

#### 1. Redis缓存策略

| 项目 | 说明 |
|------|------|
| **缓存Key格式** | `geocode:regeo:113.1234567:22.4567890`（经纬度精确7位小数） |
| **缓存Value** | 地址字符串 |
| **过期时间** | 24小时 |
| **缓存时机** | 成功/失败都缓存（避免频繁失败请求） |

#### 2. 经纬度精度

- 精确到小数点后7位（约0.01米精度）
- 格式化示例：`String.format("%.7f", longitude)`
- Redis缓存Key使用7位精度

#### 3. 地址拼接逻辑

```java
StringBuilder address = new StringBuilder();
if (province != null && !province.isEmpty()) address.append(province);
// 避免直辖市重复（北京市、上海市等）
if (city != null && !city.equals(province)) address.append(city);
if (district != null && !district.isEmpty()) address.append(district);
if (street != null && !street.isEmpty()) address.append(street);
```

#### 4. 异常处理

| 异常场景 | 处理方式 | 是否缓存 |
|---------|---------|---------|
| 经纬度参数为null | 返回"未知地址" | ❌ 不缓存 |
| API Key未配置 | 返回"未知地址" | ❌ 不缓存 |
| 高德API返回status≠1 | 返回"未知地址"并记录日志 | ✅ 缓存 |
| HTTP调用异常 | 返回"未知地址"并记录日志 | ✅ 缓存 |
| Redis查询/缓存异常 | 继续调用API或忽略，不影响业务 | - |

### 高德API说明

#### API地址

`https://restapi.amap.com/v3/geocode/regeo`

#### 请求参数

| 参数 | 说明 | 示例 |
|------|------|------|
| `key` | 高德API Key | `adf11581478d2ae3397fbb35ddc30067` |
| `location` | 经度,纬度（7位精度） | `113.1234567,22.4567890` |
| `extensions` | 返回信息类型 | `base`（基础信息） |

#### 响应示例

```json
{
  "status": "1",
  "info": "OK",
  "infocode": "10000",
  "regeocode": {
    "addressComponent": {
      "province": "广东省",
      "city": "深圳市",
      "district": "南山区",
      "street": "深南大道",
      "streetNumber": ""
    }
  }
}
```

### 注意事项

#### 1. 坐标系说明

- **高德地图坐标系**：GCJ-02（火星坐标系）
- **GPS原始坐标系**：WGS-84
- **重要**：如果数据来源是GPS（WGS-84），需要先进行坐标转换
- **重要**：如果数据已经是高德坐标（如从前端高德地图获取），可直接使用

#### 2. API配额限制

- 高德API有调用频率限制和配额（具体请查看高德开发者后台）
- Redis缓存可有效减少API调用次数
- 建议监控API调用次数，避免超限

#### 3. 生产环境配置

- 建议使用环境变量配置API Key：`${AMAP_KEY}`
- 在启动命令中设置：`--spring.yml.geocode.amap-key=your_key`
- 或在服务器环境变量中设置：`export AMAP_KEY=your_key`

#### 4. 性能优化

- ✅ Redis缓存避免重复API调用
- ✅ 经纬度精度控制在7位（避免缓存Key冗余）
- ✅ 失败结果也缓存（避免频繁失败请求）
- ✅ 异常不影响业务流程（返回默认值）

### 验证测试

#### Redis缓存验证

```bash
# 查看缓存Key
redis-cli keys "geocode:regeo:*"

# 查看缓存内容
redis-cli get "geocode:regeo:113.1234567:22.4567890"

# 查看缓存过期时间
redis-cli ttl "geocode:regeo:113.1234567:22.4567890"
```

#### 日志验证

查看应用日志，关注以下关键日志：

```
# 首次调用API
[callAmapRegeoApi] 调用高德API: longitude=113.1234567, latitude=22.4567890
[callAmapRegeoApi] 获取地址成功: address=广东省深圳市南山区深南大道

# 缓存命中
[getAddressByCoordinate] 从缓存获取地址: longitude=113.1234567, latitude=22.4567890

# 缓存写入
[getAddressByCoordinate] 地址已缓存: key=geocode:regeo:113.1234567:22.4567890
```

### 修改文件汇总

| 文件 | 修改内容 |
|------|---------|
| `GeocodeUtils.java` | 创建高德逆地理编码工具类 |
| `application.yaml` | 新增高德配置项（基础配置） |
| `application-local.yaml` | 新增高德API Key配置 |
---

## 腾讯文档同步接口（syncFromTencentDocs）

### 概述

从腾讯文档在线表格爬取演出时间表数据，自动解析、匹配、导入到数据库，并生成执行结果Excel上传OSS。

**调用场景**：B端管理后台手动调用，增量导入（与Excel导入逻辑一致）

**接口路径**：`POST /admin-api/system/performanceSchedule/syncFromTencentDocs`

### 配置说明

#### application.yaml 配置项

```yaml
yudao:
  tencent-docs:
    client-id: bd5259a5283c4e4a96592ccc4b8b6f33  # 应用ID
    access-token: eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJjbHQiOiJiZDUyNTlhNTI4M2M0ZTRhOTY1OTJjY2M0YjhiNmYzMyIsInR5cCI6MSwiZXhwIjoxNzg5NzgzNzE4LjY1MDE0NSwiaWF0IjoxNzg3MTkxNzE4LjY1MDE0NSwic3ViIjoiN2U1Y2UxODA0M2MzNGZiZDlmYzU0ZDRkYWYwZTYzNGEifQ.jCxEPUKeA6u69URRCIGS9KonyTCk-zcJYPanSX9ElcA  # Bearer Token (有效期至2026-09-19)
    open-id: 7e5ce18043c34fbd9fc54d4daf0e634a      # 用户Open ID
    api-base-url: https://docs.qq.com/openapi/      # API基础URL
    enabled: true                                   # 是否启用
    file-id: DTndDYnhkTHhaTEpR                      # 腾讯文档ID（演出时间表）
    car-file-id: DTm1ZZ0VRSEVxY0Fz                  # 腾讯文档ID（观光车车辆）
    amusement-file-id: DTmF6VXVUZEtJaWpa            # 腾讯文档ID（游乐项目，独立文档）
    amusement-sheet-id: BB08J2                      # 游乐项目 sheet ID
    self-shop-file-id: DTk9FSmJZV0tBaExT            # 腾讯文档ID（自营商店营业时间）
    self-shop-sheet-id: BB08J2                      # 自营商店 sheet ID
```

#### 环境配置覆盖

| 环境 | 配置文件 | file-id（演出） | car-file-id（观光车） | amusement-file-id（游乐） | self-shop-file-id（自营商店） |
|------|---------|-----------------|----------------------|---------------------------|-------------------------------|
| 默认(local) | `application.yaml` | `DTndDYnhkTHhaTEpR` | `DTm1ZZ0VRSEVxY0Fz` | `DTmF6VXVUZEtJaWpa` | `DTk9FSmJZV0tBaExT` |
| 测试(sit) | `application-sit.yaml` | `DTndDYnhkTHhaTEpR` | `DTm1ZZ0VRSEVxY0Fz` | `DTmF6VXVUZEtJaWpa` | `DTk9FSmJZV0tBaExT` |
| 生产(prod) | `application-prod.yaml` | `DSEt0QXdDeXNKa2JR` | `DTm1ZZ0VRSEVxY0Fz` | `DTHZwTUttbU5OcktJ` | `DTEFNRVF0Vk92UEVp` |

> 各 file-id 各对应一份独立文档（演出时间表 / 观光车车辆 / 游乐项目 / 自营商店），互不复用。演出时间表 local/sit 用 `DTndDYnhkTHhaTEpR`、prod 用 `DSEt0QXdDeXNKa2JR`（列序相反，见下文注意事项）；游乐与自营商店 sheet-id 各环境统一 `BB08J2`。

#### 腾讯文档的四个同步模块

| 模块 | 接口 | fileId来源 | 数据列 |
|------|------|-----------|--------|
| 演出时间数据同步 | `POST /admin-api/system/performanceSchedule/syncFromTencentDocs` | `yudao.tencent-docs.file-id`（配置注入） | 5列：地点、名称、时长、时间、日期 |
| 观光车车辆数据同步 | `POST /admin-api/system/sightseeing/car-vehicle/syncFromTencentDocs?fileId=` | `yudao.tencent-docs.car-file-id`（配置注入，可选参数覆盖） | 4列：车牌号、车牌颜色、运营时间、状态 |
| 游乐项目等待时间同步 | `POST /admin-api/system/amusementProgram/syncFromTencentDocs` | `yudao.tencent-docs.amusement-file-id` + `amusement-sheet-id`（独立文档，与演出文档分离） | 6列：项目名称、运营时间、开放起/止时间、等待时间、运营状态 |
| 自营商店营业时间同步 | `POST /admin-api/system/shoppingFacility/syncFromTencentDocs` | `yudao.tencent-docs.self-shop-file-id` + `self-shop-sheet-id`（独立文档） | 5列：商店名称、运营时间文本(忽略)、开放起/止时间、运营状态 |

> 游乐项目同步原仅 Quartz 定时触发（`amusementProgramSyncJob`），后补手动端点供 B 端手机页（`/tencent-sync`）触发；端点限制仅世界之窗租户（tenantId=125）可调用（数据固定写入 125）。

### 腾讯文档表格结构

> **注意**：当前代码按新文档结构（`DTndDYnhkTHhaTEpR`）实现，col0=演出地点/区域、col1=演出名称。旧文档（`DSEt0QXdDeXNKa2JR`）列顺序相反（col0=名称、col1=地点），如切换回旧文档需同步调整代码。

| 行号 | 内容 | 处理方式 |
|------|------|---------|
| 第1行（索引0） | 演出时间表名称（含时间范围，如"深圳世界之窗演出时刻表 20260702-20260731"） | 解析为 `scheduleName` + `useTimeStart/End` |
| 第2行（索引1） | 表头（演出地点/区域、演出名称、演出时长、09:00、10:00...） | **跳过**（用于解析时间段列和日期列） |
| 第3行起（索引2+） | 数据行 + 节目大类标记行 | **逐行解析** |

### 数据行列结构（5列）

| 列索引 | 字段 | 腾讯文档返回格式 | 继承规则 |
|--------|------|-----------------|---------|
| col0 | 演出地点 | `{"cellValue":{"text":"前广场"}}` | 空值继承上一地点 |
| col1 | 演出名称 | `{"cellValue":{"text":"升国旗仪式"}}` | 空值继承上一名称 |
| col2 | 演出时长 | `{"cellValue":{"number":30}}` 或 `{"cellValue":{"text":"5min"}}` 或 `{"cellValue":{"text":"30分钟"}}` | 空值继承上一时长 |
| col3+ | 演出时间 | `{"cellValue":{"time":{"hour":10,"minute":0}}}` 或 `{"cellValue":{"text":"11:30/20:20"}}` | 空值继承上一时间 |
| dateColumn | 演出日期 | `{"cellValue":{"text":"周六、周日"}}` | **不继承** |

> **dateColumnIndex 动态解析**：表头从 col3 开始扫描，匹配 `\d{1,2}:\d{2}` 的列归为时间段（timeSlotHeaders），遇到非时间格式的列记为 dateColumnIndex 并停止扫描；若全部为时间列，则 dateColumnIndex = 3 + timeSlotHeaders.size()（指向最后一列的下一列，实际取值为空）。

### 行过滤逻辑

**判断在继承之前执行，使用原始值（col0-col4）判断**：

| 行类型 | 判断条件 | 处理方式 |
|--------|---------|---------|
| **全空行** | col0-col4全部为空 | `continue` 直接跳过，不创建rowResult |
| **节目大类标记行** | col1有值，col0/col3/col4全部为空 | 设置 `currentCategory=col1`，然后 `continue` 跳过 |
| **数据行** | 不符合上述条件 | 执行继承逻辑，创建rowResult |

### 继承机制详解

**继承顺序**：名称 → 地点 → 时长 → 时间（演出日期不继承）

```java
String currentProgramName = "";
String currentLocation = "";
Integer currentDuration = null;
String currentTime = "";

// 继承逻辑示例（名称）
if (StrUtil.isNotEmpty(col1)) {
    currentProgramName = col1;  // 有值：更新当前值
} else {
    col1 = currentProgramName;  // 空值：继承上一值
    if (StrUtil.isNotEmpty(currentProgramName)) {
        inheritInfo.append("名称继承");  // 记录继承信息
    }
}
```

**继承信息列示例**：

| 继承信息列 | 含义 |
|-----------|------|
| `地点继承,名称继承,时长继承,时间继承` | 全部继承 |
| `地点继承,时长继承` | 只继承地点和时长 |
| (空) | 无继承，全部是原始值 |

### 时长解析逻辑

**parseDurationFromTencentDoc 方法**支持以下格式：

| 格式 | 示例 | 返回值 |
|------|------|--------|
| 纯数字 | `30` | `30` |
| 数字+中文单位 | `30分钟`、`30分` | `30` |
| 数字+英文单位 | `5min`、`15min` | `5`、`15` |
| 其他格式（提取数字） | `约30分钟左右` | `30` |
| 空值 | - | `null`（继承上一值） |

**时长fallback**：如果解析失败，查询 `performance_program_detail_info` 表获取节目默认时长。

### 单元格解析方法

#### getCellTextFromJson

支持的数据类型：

| 类型 | 腾讯文档格式 | 处理逻辑 |
|------|-------------|---------|
| text | `{"cellValue":{"text":"前广场"}}` | `return cellValue.get("text").asText()` |
| number | `{"cellValue":{"number":30}}` | `return cellValue.get("number").asText()` |

#### getCellTimeFromJson

支持的数据类型：

| 类型 | 腾讯文档格式 | 处理逻辑 |
|------|-------------|---------|
| time对象 | `{"cellValue":{"time":{"hour":10,"minute":30,"second":30}}}` | 格式化为 `10:31`（second ≥ 30 进位到分钟，含跨小时/跨天） |
| text | `{"cellValue":{"text":"11:30/20:20"}}` | 直接返回文本（若匹配 `HH:mm:ss` 则截断为 `HH:mm`） |

### 匹配逻辑

| 步骤 | 说明 | 失败处理 |
|------|------|---------|
| 1. 匹配节目 | 根据 `currentProgramName` 查询 `performance_program_basic_info` 表 | 设置失败原因："演出名称未匹配到节目" |
| 2. 匹配地点 | 根据 `currentLocation` 查询 `scenic_spot_coordinate_info` 表（排除relation_type=3） | 设置失败原因："演出地点与节目地点不匹配" |
| 3. Fallback时长 | 如果时长为null，查询 `performance_program_detail_info` 表获取节目默认时长 | 不设置时长 |

### 生成结果Excel

**Excel列结构（10列）**：

| 列序号 | 列名 | 说明 |
|--------|------|------|
| 1 | 演出地点/区域 | 继承后的值 |
| 2 | 演出名称 | 继承后的值 |
| 3 | 演出时间 | 继承后的值 |
| 4 | 演出日期 | 原始值（不继承） |
| 5 | 演出时长(分钟) | 继承后的值 + "分钟" |
| 6 | 继承信息 | 如 "地点继承,名称继承,时长继承" |
| 7 | 执行结果 | 成功/失败 |
| 8 | 失败原因 | 失败时的错误信息 |
| 9 | 匹配节目ID | 成功时的节目ID |
| 10 | 匹配地点ID | 成功时的地点ID |

### OSS上传

使用 **OSSUtil.uploadFile**（阿里云OSS SDK），不使用 FileService（AWS S3 SDK）。

结果 Excel 上传统一走字典 `oss_upload_file_config` key=`jobUploadFile`（路径 `guided-excursion/jobUploadFile/`，由 OssFileCleanupJob 3 天回收）：

| 模块 | 上传调用 | 结果文件名 |
|------|---------|-----------|
| 演出时间同步 | `uploadFile(file, "jobUploadFile")` | `演出时间同步结果_<净化后时间表名>_<yyyyMMddHHmmss>.xlsx` |
| 游乐项目同步 | `uploadFile(file, "jobUploadFile")` | `游乐项目同步结果_<yyyyMMddHHmmss>.xlsx` |
| 自营商店同步 | `uploadFile(file, "jobUploadFile")` | `自营商店同步结果_<yyyyMMddHHmmss>.xlsx` |

> 时间表名可能含空格/特殊字符，落 OSS key 前会替换为 `_`（`replaceAll`），避免生成的下载 URL 异常。

### 返回结构

**TencentDocsSyncRespVO**（演出时间 / 游乐项目 / 观光车 / 自营商店同步共用）：

| 字段 | 类型 | 说明 |
|------|------|------|
| scheduleId | Long | 新创建的演出时间表ID |
| scheduleName | String | 演出时间表名称 |
| totalCount | Integer | 数据行总数 |
| successCount | Integer | 成功导入行数 |
| failCount | Integer | 失败行数 |
| ossUrl | String | OSS结果Excel下载地址 |
| message | String | 执行结果消息 |
| failDetails | List&lt;TencentDocsSyncFailDetailVO&gt; | 失败明细列表（演出时间/游乐项目/自营商店同步填充，观光车同步不填；全部成功或异常时为空） |

**TencentDocsSyncFailDetailVO**（`controller/admin/agentBackend/vo/`，演出时间/游乐项目/自营商店同步共用）：

| 字段 | 说明 | 演出时间同步来源 | 游乐项目同步来源 |
|------|------|----------------|----------------|
| name | 演出名称 / 项目名称 | rowResult.programName | item.amusementName |
| status | 失败 / 未匹配 / 校验失败 | rowResult.result（恒为"失败"） | item.result（四态中非"成功"） |
| location | 演出地点/区域 | rowResult.location | —（无此概念） |
| date | 演出日期 | rowResult.date | — |
| time | 演出时间 / 开放时间 | rowResult.time | openingStartTime~openingEndTime（均为空则 null） |
| failReason | 失败原因 | rowResult.failReason | item.failReason |

> failDetails 供 B 端手机页（`/tencent-sync`，scenic_pilot_admin_web `views/tencentDocsSync`）直接渲染失败列表，无需下载 Excel；Excel 明细仍照常生成上传 OSS。

### 关键决策

| 决策项 | 说明 |
|--------|------|
| 演出时长 | **双向**（2026-09-16 起）：① 演出表时长 = 腾讯文档col2优先、节目详情表兜底（col2为空时）；② 同步事务内**守卫式回写** `performance_program_detail_info.performance_duration` —— 文档col2有值且与现值不同才 UPDATE（幂等，值相同不发写、不刷update_time）；col2空保留B端人工值；同节目多行冲突取第一条。仅更新已有详情行，不新建 |
| 合并单元格 | 返回空字符串""，不是null，需要继承上一行有效值 |
| 演出日期 | 不继承，直接使用原值 |
| OSS上传 | 统一使用OSSUtil（阿里云SDK），不使用FileService（AWS S3 SDK）；结果Excel上传 configKey=`jobUploadFile` |
| BaseDO.deleted | Boolean类型，配置文件logic-delete-value: 1/0 |
| 列顺序 | 按新文档（`DTndDYnhkTHhaTEpR`）实现：col0=演出地点/区域、col1=演出名称。旧文档（`DSEt0QXdDeXNKa2JR`）列顺序相反，切换需改代码 |
| API范围限制 | `fetchSheetData` 范围上限约 10000 单元格，超出返回 `RangeSize Validate error`。当前使用 `A1:AB350`（28列×350行=9800） |
| 事务拆分 | `syncFromTencentDocs` 无事务（API+解析+匹配），`self.saveSyncResult` 有 `@Transactional`（仅DB写入），Excel/OSS 在事务外。通过 `@Lazy` 自注入实现 |

### 关键文件位置

| 文件 | 说明 |
|------|------|
| `PerformanceScheduleController.java` | 接口入口：`/syncFromTencentDocs` |
| `PerformanceScheduleServiceImpl.java` | 核心解析逻辑：继承、匹配、Excel生成、OSS上传 |
| `SightseeingCarVehicleController.java` | 观光车车辆同步入口：`/car-vehicle/syncFromTencentDocs` |
| `SightseeingCarVehicleServiceImpl.java` | 观光车车辆同步逻辑：解析车牌号/颜色/运营时间，新增或更新 |
| `TencentDocsUtils.java` | 腾讯文档API调用工具类 |
| `TencentDocRowResult.java` | 行解析结果VO（含inheritInfo字段） |
| `TencentDocsSyncRespVO.java` | 同步结果响应VO（演出时间+观光车车辆共用） |
| `OSSUtil.java` | 阿里云OSS上传工具类 |
| `PathMultipartFile.java` | Path转MultipartFile工具类 |
| `application.yaml` | 腾讯文档file-id/car-file-id配置 |

### 注意事项

#### 1. Token有效期

- `access_token` 为Bearer Token，有效期30天，需定期关注
- 当前Token过期时间：**2026-09-19**（签发于2026-08-20）
- Token过期需要重新获取并更新 `application.yaml` 中的 `access-token` 配置

#### 2. API调用频率

- 腾讯文档API有频率限制
- 建议定时爬取频率为每天1次

#### 3. API范围限制（RangeSize）

腾讯文档 V3 API 的 `fetchSheetData` 范围查询有**单元格总数上限（约 10000 个）**，超出时返回错误：

```json
{"code": 400001, "message": "Req Parameters RangeSize Validate error"}
```

| 范围 | 单元格数 | 结果 |
|------|---------|------|
| `A1:Z200` | 5200 | ✅ 成功 |
| `A1:AB350` | 9800 | ✅ 成功（当前使用） |
| `A1:Z350` | 9100 | ✅ 成功 |
| `A1:Z500` | 13000 | ❌ RangeSize Validate error |
| `A1:ZZ1000` | 702000 | ❌ RangeSize Validate error |

> `TencentDocsUtils.fetchSheetData` 默认范围已从 `A1:Z1000` 改为 `A1:AB350`，覆盖所有 sheet（最大 197行27列）。观光车同步使用 `A1:Z200`（5200）无需改动。

#### 4. 数据一致性

- 爬取数据后需要对比现有数据
- 增量更新演出时间表

#### 5. 租户隔离

- 演出节目数据通常在特定租户下（如 `tenant_id=125`），需用对应租户账号登录
- MyBatis Plus 租户拦截器自动注入 `tenant_id` 条件，租户不匹配会导致节目名称全部匹配失败

#### 6. gridData 数据结构

腾讯文档 V3 API 返回的单元格结构为 `rows[i].values[]`（数组，按列索引有序），**不是** `rows[i].cells{}`（Map）。解析方法 `getCellTextFromJson` / `getCellTimeFromJson` 均通过 `values.get(colIndex)` 访问。

#### 7. 联调测试结果（2026-07-07）

使用 `fileId=DTndDYnhkTHhaTEpR`、`tenant-id=125`（adminSJZC 账号）调用结果：

| 指标 | 数值 |
|------|------|
| 总行数 | 51 |
| 成功导入 | 23 |
| 失败 | 28 |

失败原因分布（均为数据问题，非代码BUG）：

| 失败类型 | 数量 | 说明 |
|---------|------|------|
| 未匹配到节目 | 24 | 节目名称在 DB 中不存在或名称不一致 |
| 地点不匹配 | 4 | 坐标配置表缺少该地点记录 |

部分名称不一致示例：
- 文档"欢乐世界狂欢大巡游" vs DB"欢乐世界大巡游"
- 文档"拿破仑传奇-灯光秀" vs DB"拿破仑传奇"

缺失地点：欧洲区-圣马可广场、欧洲区-侏罗纪水世界、欧洲区-阿尔卑斯冰雪世界、亚洲区-9037街

### setTimeSlotField 时间段映射

`setTimeSlotField` 方法将解析出的演出时间按 hour 值存入 `PerformanceScheduleDetail` 的对应时间段字段。每个字段覆盖其标签**前一小时**的范围（如 `thirteen` 字段存 12:00-12:59 的时间，对应表头 13:00 列下的数据）。

**字段映射规则**：

| 字段 | 标签 | 覆盖范围 | hour 条件 |
|------|------|---------|----------|
| beforeTwelve | 12:00前 | 00:00-11:59 | `hour < 12` |
| thirteen | 13:00 | 12:00-12:59 | `hour == 12` |
| fourteen | 14:00前 | 13:00-13:59 | `hour == 13` |
| fifteen | 15:00 | 14:00-14:59 | `hour == 14` |
| sixteen | 16:00 | 15:00-15:59 | `hour == 15` |
| seventeen | 17:00 | 16:00-16:59 | `hour == 16` |
| eighteen | 18:00 | 17:00-17:59 | `hour == 17` |
| nineteen | 19:00 | 18:00-18:59 | `hour == 18` |
| twentyAfter | 20:00后 | 19:00+ | `hour >= 19` |

> **注意**：此映射逻辑仅用于腾讯文档同步（`setTimeSlotField` 方法）。Excel 导入按列索引映射（L1046-1054），不调用此方法。

#### 历史 BUG 修复（2026-07-07）

**问题**：原代码 hour 边界全部偏移 1（`hour <= 12` / `hour == 13` / ... / `hour >= 20`），导致 12:00-19:59 的时间全部存入错误字段（83% 错误率）。

**修复**：所有 hour 边界左移 1（`hour < 12` / `hour == 12` / ... / `hour >= 19`）。

**验证**：修复后 67/67 时间点全部正确映射，包括跨多个字段的多时段节目（如"非洲奇遇记"7 个时间点、"神秘印第安"7 个时间点）。

---

## V7 坐标配置表address字段改造

### 概述

在 `scenic_spot_coordinate_info` 表新增 `address` 字段，存储从高德逆地理编码API获取的地址信息。H5端和B端查询时直接返回该字段，避免实时调用高德API。

### 数据库变更

**迁移脚本**：`V7__add_address_to_coordinate.sql`

| 表名 | 字段 | 类型 | 说明 |
|------|------|------|------|
| `scenic_spot_coordinate_info` | `address` | `VARCHAR(255)` | 地址信息（高德逆地理编码API返回的formatted_address） |

- 字段允许为空（NULL），历史数据不回填
- 新增/更新坐标时自动调用高德API填充

### 坐标系说明

| 环节 | 坐标系 | 说明 |
|------|--------|------|
| 前端传来 | GCJ-02 | 高德坐标系 |
| 调用高德API | GCJ-02 | 高德API要求使用GCJ-02 |
| 存储到坐标配置表 | WGS-84 | 经纬度转换为WGS-84后存储 |
| 存储address | - | 高德API返回的formatted_address |

### address获取时机

| 场景 | 方法 | address获取方式 |
|------|------|---------------|
| 正向同步新增 | `syncAddCoordinate` | GCJ-02坐标调用高德API |
| 正向同步更新（坐标变化） | `syncUpdateCoordinate` | GCJ-02坐标调用高德API |
| 正向同步更新（坐标未变） | `syncUpdateCoordinate` | **补全历史null address**：WGS-84→GCJ-02后调用高德API |
| B端手动新增 | `addScenicSpotCoordinate` | GCJ-02坐标调用高德API |
| B端手动更新（坐标变化） | `updateScenicSpotCoordinate` | 根据输入坐标系调用高德API |
| B端手动更新（坐标未变） | `updateScenicSpotCoordinate` | **补全历史null address**：WGS-84→GCJ-02后调用高德API |
| 批量新增自定义地点 | `batchAddCustomLocations` | GCJ-02坐标调用高德API |

### 历史null address补全机制

在 `updateScenicSpotCoordinate` 和 `syncUpdateCoordinate` 的坐标未变分支中，检查 `existing.getAddress() == null`：
- 如果address为null，将现有WGS-84坐标转为GCJ-02后调用高德API获取address
- 如果address已有值，不做额外操作

```java
if (existing.getAddress() == null) {
    double[] gcj02 = CoordinateTransformUtils.wgs84ToGcj02(
        existing.getLongitude().doubleValue(), existing.getLatitude().doubleValue());
    String address = geocodeUtils.getAddressByCoordinate(gcj02[0], gcj02[1]);
    updateInfo.setAddress(address);
}
```

### addScenicSpotCoordinate 新增时获取address

改造前：直接存储前端传入的GCJ-02坐标，不获取address，不进行坐标转换。

改造后：
1. GCJ-02 → WGS-84 转换
2. 使用GCJ-02坐标调用高德API获取address
3. 存储WGS-84坐标 + address到坐标配置表

### H5端address字段改造

#### 演出节目

| 接口 | address位置 | 获取逻辑 |
|------|------------|---------|
| 演出列表 | 外层 + TimeData内层 | 外层：nextTime对应地点的address；内层：每个地点的address |
| 演出详情 | 外层 + TimeData内层 | 同上 |

#### 景点

| 接口 | address位置 | 获取逻辑 |
|------|------------|---------|
| 景点列表 | 外层 | 从 `coordinateMap.get(spotId).getAddress()` 获取 |
| 景点详情 | 外层 | 从 `queryCoordinatesByRelationIds(scenicType, 1, [id])` 获取 |

#### 游乐项目

| 接口 | address位置 | 获取逻辑 |
|------|------------|---------|
| 游乐列表 | 外层 | 从 `coordinateMap.get(amusementId).getAddress()` 获取 |
| 游乐详情 | 外层 | 从 `queryCoordinatesByRelationIds(null, 2, [id])` 获取 |

#### 服务设施

| 接口 | address位置 | 获取逻辑 |
|------|------------|---------|
| 购物列表 | 外层 | 从 `coordinateMap.get(shoppingId).getAddress()` 获取 |
| 购物详情 | 外层 | 从 `queryCoordinatesByRelationIds(scenicType, 3, [id])` 获取 |

### 批量查询address BUG修复

**问题**：`ScenicSpotCoordinateServiceImpl.queryCoordinatesByIds()` 方法在DO→VO映射时缺少 `vo.setAddress(info.getAddress())`，导致所有通过该方法查询的address返回null。

**影响范围**：全局20+次调用，涉及H5和B端10+个接口。

**修复**：在 `queryCoordinatesByIds()` 方法的VO转换循环中添加 `vo.setAddress(info.getAddress())`。

### 修改文件汇总

| 文件 | 修改内容 |
|------|---------|
| `V7__add_address_to_coordinate.sql` | 新增address字段 |
| `ScenicSpotCoordinateServiceImpl.java` | `addScenicSpotCoordinate`：新增时获取address；`queryCoordinatesByIds`：修复address缺失；`updateScenicSpotCoordinate`/`syncUpdateCoordinate`：坐标未变时补全null address |
| `WindowTheWorldDataServiceImpl.java` | 演出列表/详情：外层+TimeData添加address |
| `AmusementRidesServiceImpl.java` | 游乐列表/详情：添加address |
| `ShoppingFacilAppServiceImpl.java` | 购物列表/详情：添加address |

---

## V8 服务设施类型字段

### 数据库变更

**迁移脚本**：`V8__add_service_facility_type.sql`

| 表名 | 字段 | 类型 | 说明 |
|------|------|------|------|
| `shopping_facility_basic_info` | `service_facility_type` | `INTEGER` | 服务设施类型（字典：service_facility_type） |

- 字段允许为空（NULL）
- 关联字典表 `service_facility_type`，用于细分服务设施设施的类型

---

## V11 公告内容字段扩容

### 背景

原公告内容限制 30 字，不满足业务需求，扩容至 1000 字。

### 数据库变更

**迁移脚本**：`V11__expand_announcement_content.sql`

| 表名 | 字段 | 类型变更 | 说明 |
|------|------|---------|------|
| `scenic_announcement` | `content` | `VARCHAR(30)` → `VARCHAR(1000)` | 公告内容(1000字内) |

### 代码变动

| 文件 | 改动 |
|------|------|
| `AnnouncementDO.java:29` | 注释 `30字内` → `1000字内` |
| `AnnouncementSaveReqVO.java:17-19` | `@Size(max = 30)` → `@Size(max = 1000)`，描述同步更新 |

---

## 游客须知字段扩容（2000字）

### 背景

游客须知（`visitorNotice`）原前端限制 500 字（景点模块已是 2000），不满足业务需求，统一扩容至 2000 字。

### 数据库

4 张详情表的 `visitor_notice` 均为 `text`（PostgreSQL），**无需迁移脚本**。

| 表名 | 字段 | 类型 |
|------|------|------|
| `performance_program_detail_info` | `visitor_notice` | text |
| `amusement_program_detail_info` | `visitor_notice` | text |
| `shopping_facility_detail_info` | `visitor_notice` | text |
| `scenic_spot_detail_info` | `visitor_notice` | text |

### 后端校验（@Size）

4 个 operate 接口均为 `@Valid @RequestBody`，ReqVO 加 `@Size` 后生效；统一文案：

```java
@Size(max = 2000, message = "游客须知不能超过 2000 个字符")
private String visitorNotice;
```

| 文件:行 | import 状态 |
|---------|------------|
| `PerformanceProgramOpReqVO.java:51` | 已有 `import jakarta.validation.constraints.Size` |
| `AmusementProgramOpReqVO.java:54` | 补 `import jakarta.validation.constraints.Size` |
| `ShoppingFacilityOpReqVO.java:51` | 补 `import jakarta.validation.constraints.Size` |
| `ScenicSpotOpReqVO.java:75` | 补 `import jakarta.validation.constraints.Size` |

> Excel 导入路径内部赋值不经 `@Valid`，`@Size` 不覆盖（DB 为 `text`，无溢出风险）。

> 注：上表 4 个 VO 的 `@Size` 变更（含 import 补齐）已随「游客须知扩容至2000字」单独提交。

### 前端（scenic_pilot_admin_web）

3 个表单 `maxlength` 500→2000 并追加规则 `{ type: 'string', max: 2000, message: '游客须知不能超过2000字', trigger: ['blur','change'] }`：

| 文件 | 改动 |
|------|------|
| `views/performance/perProgram/PerForm.vue` | `maxlength="2000"` + rule |
| `views/amusementRide/AmuseForm.vue` | `maxlength="2000"` + rule |
| `views/shoppingFacilities/shoppingFacForm.vue` | `maxlength="2000"` + rule |
| `views/attManagement/attInformation/attForm.vue` | 原已 2000，未改 |

### 验证

- `mvn -pl yudao-module-system -am compile` 通过
- `eslint` 通过

---

## 坐标系双向同步改造

### 概述

明确业务表与坐标配置表的坐标系分离策略：业务表存储GCJ-02（高德坐标系，供B端高德地图使用），坐标配置表存储WGS-84（供H5端使用）。双向同步时确保不互相覆盖坐标系。

### 核心原则

| 表 | 存储坐标系 | 用途 |
|---|----------|------|
| 业务表（景点/游乐/购物/节目） | **GCJ-02** | B端高德地图标点、B端查询返回 |
| 坐标配置表 | **WGS-84** | H5端展示、距离计算、address获取 |

### 前端输入坐标系

所有前端（B端+H5）传入的经纬度均为**GCJ-02**（高德坐标系），包括：
- B端景点/游乐/购物新增/编辑
- B端坐标配置页面编辑
- H5用户定位为**WGS-84**

### 正向同步改造（业务表→坐标配置表）

#### syncAddCoordinate

**改造前**：
1. GCJ-02 → WGS-84 转换
2. 存储WGS-84到坐标配置表
3. `reverseSyncCoordinate(wgsLongitude, wgsLatitude)` — 将WGS-84写回业务表 ❌

**改造后**：
1. GCJ-02 → WGS-84 转换
2. 存储WGS-84到坐标配置表
3. **不调用** `reverseSyncCoordinate` — 业务表保持GCJ-02 ✅

#### syncUpdateCoordinate（GCJ-02分支）

**改造前**：
1. GCJ-02 → WGS-84 转换
2. 更新坐标配置表为WGS-84
3. `reverseSyncCoordinate(wgsLongitude, wgsLatitude)` — 将WGS-84写回业务表 ❌

**改造后**：
1. GCJ-02 → WGS-84 转换
2. 更新坐标配置表为WGS-84
3. **不调用** `reverseSyncCoordinate` — 业务表保持GCJ-02 ✅

#### syncUpdateCoordinate（WGS-84分支）

输入坐标与现有坐标一致（WGS-84格式，可能来自反向同步场景），不做坐标转换，**无反向同步调用**，无需改动。

### 反向同步改造（坐标配置表→业务表）

#### updateScenicSpotCoordinate

**改造前**：`reverseSyncCoordinate(relationType, relationId, wgsLongitude, wgsLatitude)` — 写WGS-84到业务表 ❌

**改造后**：确保写回业务表的是**GCJ-02**：

| 输入格式 | reverseSyncLng/Lat | 说明 |
|---------|-------------------|------|
| GCJ-02（前端传入） | `reqVO.getLongitude()/getLatitude()`（原始GCJ-02） | 直接传入，无需转换 |
| WGS-84（已有坐标未变） | `wgs84ToGcj02(wgsLng, wgsLat)` 后的GCJ-02 | 转换后传入 |

```java
BigDecimal reverseSyncLng;
BigDecimal reverseSyncLat;

if (isWGS84) {
    // WGS-84输入：转为GCJ-02后反向同步
    double[] gcj02 = CoordinateTransformUtils.wgs84ToGcj02(wgsLongitude.doubleValue(), wgsLatitude.doubleValue());
    reverseSyncLng = BigDecimal.valueOf(gcj02[0]);
    reverseSyncLat = BigDecimal.valueOf(gcj02[1]);
} else {
    // GCJ-02输入：直接用原始值反向同步
    reverseSyncLng = longitude;  // reqVO.getLongitude()
    reverseSyncLat = latitude;   // reqVO.getLatitude()
}

reverseSyncCoordinate(relationType, relationId, reverseSyncLng, reverseSyncLat);
```

### 数据流转示意图

```
前端传入 GCJ-02
       │
       ▼
  业务表存储 GCJ-02 ────────────────────── B端查询返回 GCJ-02
       │                                          │
       │ syncAddCoordinate / syncUpdateCoordinate  │ 高德地图标点使用
       ▼                                          ▼
  坐标配置表存储 WGS-84 ──────────────────── H5端查询返回 WGS-84
       │                                          │
       │ (不调用reverseSyncCoordinate)             │ 距离计算使用 WGS-84
       ▼                                          ▼
  业务表保持 GCJ-02 ✅                     H5用户定位为 WGS-84

B端坐标配置页面编辑：
  前端传入 GCJ-02
       │
       ▼
  坐标配置表存储 WGS-84（GCJ-02→WGS-84转换）
       │
       │ reverseSyncCoordinate(GCJ-02)
       ▼
  业务表写回 GCJ-02 ✅
```

### 修改文件汇总

| 文件 | 改造内容 |
|------|---------|
| `ScenicSpotCoordinateServiceImpl.java` | `syncAddCoordinate`：移除 `reverseSyncCoordinate` 调用 |
| `ScenicSpotCoordinateServiceImpl.java` | `syncUpdateCoordinate` GCJ-02分支：移除 `reverseSyncCoordinate` 调用 |
| `ScenicSpotCoordinateServiceImpl.java` | `updateScenicSpotCoordinate` 坐标变化分支：`reverseSyncCoordinate` 改传GCJ-02（`reverseSyncLng`/`reverseSyncLat`） |

---

## H5端经纬度统一WGS-84改造

### 概述

H5端所有接口的经纬度返回统一从坐标配置表（WGS-84）获取，不再使用业务表（GCJ-02），确保H5端展示和距离计算使用一致的坐标系。

### 改造方案

采用**方案C：H5统一从坐标配置表读经纬度**，与现有演出节目TimeData模式一致。

| 决策项 | 说明 |
|--------|------|
| 数据源 | 坐标配置表（WGS-84） |
| fallback | 坐标配置表无记录时回退业务表（GCJ-02） |
| 距离计算 | 统一使用坐标配置表的WGS-84经纬度 |
| 用户定位 | 前端传入的 `reqVO.getLat()/getLng()` 为WGS-84 |
| 不影响B端 | B端查询仍返回业务表的GCJ-02 |

### 改造前问题

改造前H5端经纬度来源混乱：

| 模块 | 外层lat/lng | TimeData内层longitude/latitude | 距离计算 |
|------|------------|-------------------------------|---------|
| 演出节目 | GCJ-02（业务表） | WGS-84（坐标配置表） | WGS-84（坐标配置表） |
| 景点 | GCJ-02（业务表） | - | GCJ-02（业务表） |
| 游乐项目 | GCJ-02（业务表） | - | GCJ-02（业务表） |
| 服务设施 | GCJ-02（业务表） | - | GCJ-02（业务表） |

问题：同一接口混用两种坐标系；用户定位（WGS-84）与业务表坐标（GCJ-02）计算距离不准确。

### 改造清单

#### WindowTheWorldDataServiceImpl.java（8个方法）

| # | 方法 | 模块 | 改造前 | 改造后 |
|---|------|------|--------|--------|
| 1 | `getWindowTheWorldData` | 演出列表 | 外层lat/lng从业务表（GCJ-02） | 外层lat/lng从nextTime对应地点coord（WGS-84） |
| 2 | `windowTheWorldDetailData` | 演出详情 | 外层lat/lng从业务表（GCJ-02） | 外层lat/lng从nextTime对应地点coord（WGS-84） |
| 3 | `getWorldWindowScenicSpot` | 景点列表 | lat/lng+距离从业务表（GCJ-02） | lat/lng+距离从coordinateMap（WGS-84） |
| 4 | `worldWindowScenicSpotDetailData` | 景点详情 | lat/lng从业务表（GCJ-02） | lat/lng从coordinates（WGS-84） |
| 5 | `getDataNearWorldWindow`-演出 | 演出附近 | 外层lat/lng从业务表（GCJ-02） | 外层lat/lng从nextTime对应地点coord（WGS-84） |
| 6 | `getDataNearWorldWindow`-景点 | 景点附近 | lat/lng+距离从业务表（GCJ-02） | 新增coordinateMap，lat/lng+距离从coordinateMap（WGS-84） |
| 7 | `getDataNearWorldWindow`-游乐 | 游乐附近 | lat/lng+距离从业务表（GCJ-02） | 新增coordinateMap，lat/lng+距离从coordinateMap（WGS-84） |
| 8 | `getDataNearWorldWindow`-购物 | 购物附近 | lat/lng+距离从业务表（GCJ-02） | lat/lng+距离从coordinateMap（WGS-84） |

#### AmusementRidesServiceImpl.java（2个方法）

| # | 方法 | 改造前 | 改造后 |
|---|------|--------|--------|
| 9 | `getAmusementRidesList` | lat/lng+距离从业务表（GCJ-02） | lat/lng+距离从coordinateMap（WGS-84） |
| 10 | `getAmusementRidesDetail` | lat/lng从业务表（GCJ-02） | lat/lng从coordinates（WGS-84） |

#### ShoppingFacilAppServiceImpl.java（2个方法）

| # | 方法 | 改造前 | 改造后 |
|---|------|--------|--------|
| 11 | `getShoppingFacilAppList` | lat/lng+距离从业务表（GCJ-02） | lat/lng+距离从coordinateMap（WGS-84） |
| 12 | `getShoppingFacilAppDetail` | lat/lng从业务表（GCJ-02） | lat/lng从coordinates（WGS-84） |

### 统一改造模式

#### 列表接口（已有coordinateMap）

```java
// 改造前
respVO.setLat(String.valueOf(businessInfo.getLatitude()));
respVO.setLng(String.valueOf(businessInfo.getLongitude()));
String distanceStr = getDistance(userLat, userLng, businessInfo.getLatitude(), businessInfo.getLongitude());

// 改造后
ScenicSpotCoordinateRespVO coord = coordinateMap.get(businessId);
if (coord != null && coord.getLatitude() != null && coord.getLongitude() != null) {
    respVO.setLat(String.valueOf(coord.getLatitude()));
    respVO.setLng(String.valueOf(coord.getLongitude()));
} else {
    respVO.setLat(String.valueOf(businessInfo.getLatitude()));
    respVO.setLng(String.valueOf(businessInfo.getLongitude()));
}

double distLat = coord != null && coord.getLatitude() != null ? coord.getLatitude().doubleValue() : businessInfo.getLatitude();
double distLng = coord != null && coord.getLongitude() != null ? coord.getLongitude().doubleValue() : businessInfo.getLongitude();
String distanceStr = getDistance(userLat, userLng, String.valueOf(distLat), String.valueOf(distLng));
```

#### 详情接口（单个查询coordinates）

```java
// 改造后
List<ScenicSpotCoordinateRespVO> coordinates = scenicSpotCoordinateService.queryCoordinatesByRelationIds(scenicType, relationType, Collections.singletonList(id));
if (coordinates != null && !coordinates.isEmpty()) {
    ScenicSpotCoordinateRespVO coord = coordinates.get(0);
    result.setAddress(coord.getAddress());
    if (coord.getLatitude() != null && coord.getLongitude() != null) {
        result.setLat(coord.getLatitude().doubleValue());  // BigDecimal → Double
        result.setLng(coord.getLongitude().doubleValue());
    }
}
```

#### 演出节目外层lat/lng

演出节目的外层lat/lng与外层address/location逻辑一致，取nextTime对应地点的坐标配置记录：

```java
// nextTime不为null时
if (nextTime != null) {
    Integer nextLocationId = timeToLocationMap.get(nextTime);
    if (nextLocationId != null) {
        List<ScenicSpotCoordinateRespVO> coordinates = scenicSpotCoordinateService.queryCoordinatesByIds(...);
        if (coordinates != null && !coordinates.isEmpty()) {
            ScenicSpotCoordinateRespVO coord = coordinates.get(0);
            windowTheWorldDataRespVO.setAddress(coord.getAddress());
            if (coord.getLatitude() != null && coord.getLongitude() != null) {
                windowTheWorldDataRespVO.setLat(String.valueOf(coord.getLatitude()));
                windowTheWorldDataRespVO.setLng(String.valueOf(coord.getLongitude()));
            }
        }
    }
} else {
    // fallback：取第一个performanceLocationIds的coord
}
```

### nearby接口新增coordinateMap

景点和游乐的nearby接口原先没有批量查询坐标配置表，需新增：

| 模块 | 新增查询 | relationType |
|------|---------|-------------|
| nearby-景点 | `queryCoordinatesByRelationIds(scenicType, 1, spotIds)` | 1 |
| nearby-游乐 | `queryCoordinatesByRelationIds(null, 2, amusementIds)` | 2 |

### VO类型注意

| VO类 | lat/lng字段类型 | coord.getLatitude()类型 | 需转换 |
|------|---------------|----------------------|--------|
| 列表VO（String） | `String` | `BigDecimal` | `String.valueOf()` |
| 详情VO（Double） | `Double` | `BigDecimal` | `.doubleValue()` |
| TimeData（BigDecimal） | `BigDecimal` | `BigDecimal` | 直接赋值 |

### 修改文件汇总

| 文件 | 改造内容 |
|------|---------|
| `WindowTheWorldDataServiceImpl.java` | 演出列表/详情外层lat/lng改为coord；景点列表/详情lat/lng+距离改为coordinateMap/coordinates；nearby四模块改造 |
| `AmusementRidesServiceImpl.java` | 列表lat/lng+距离改为coordinateMap；详情lat/lng改为coordinates |
| `ShoppingFacilAppServiceImpl.java` | 列表lat/lng+距离改为coordinateMap；详情lat/lng改为coordinates |

---

## B端查询ID混淆BUG修复

### 问题描述

B端查询接口使用 `queryCoordinatesByIds(业务ID)` 查询坐标配置表address，但该方法期望传入**主键ID**，传入业务ID（spotId/amusementId/shoppingId）导致查询失败，address返回null。

### 原因分析

| 方法 | 期望参数 | 实际传入 | 结果 |
|------|---------|---------|------|
| `queryCoordinatesByIds` | 坐标配置表主键ID | 业务ID（spotId等） | `selectById(业务ID)` 查不到数据 |

### 正确方法

应使用 `queryCoordinatesByRelationIds(scenicType, relationType, relationIds)`，该方法通过 `relation_type + relation_id` 查询：

```java
// Mapper实现
default List<ScenicSpotCoordinateControllerInfo> selectByRelationTypeAndIds(
        Integer scenicType, Integer relationType, List<Integer> relationIds) {
    return selectList(new LambdaQueryWrapperX<ScenicSpotCoordinateControllerInfo>()
        .eqIfPresent(ScenicSpotCoordinateControllerInfo::getScenicType, scenicType)
        .eq(ScenicSpotCoordinateControllerInfo::getRelationType, relationType)
        .in(ScenicSpotCoordinateControllerInfo::getRelationId, relationIds)
        .eq(ScenicSpotCoordinateControllerInfo::getDeleted, 0));
}
```

### 修复清单

| 文件 | 改造前 | 改造后 |
|------|--------|--------|
| `ShoppingFacilityServiceImpl.java` | `queryCoordinatesByIds([shoppingIdNew])` | `queryCoordinatesByRelationIds(scenicType, 3, [shoppingIdNew])` |
| `AmusementProgramServiceImpl.java` | `queryCoordinatesByIds([amusementIdNew])` | `queryCoordinatesByRelationIds(null, 2, [amusementIdNew])` |

### 游乐项目scenicType传null

`AmusementProgramBasicInfo` 没有 `scenicType` 字段，其坐标配置记录的 `scenic_type` 存储的是 `amusementType`（非固定值1），因此查询时 `scenicType` 传 `null`，由 `eqIfPresent` 跳过该条件。

---

## selectByRelationTypeAndIds支持scenicType=null

### 概述

`ScenicSpotCoordinateControllerInfoMapper.selectByRelationTypeAndIds()` 方法原先使用 `.eq(scenicType)` 生成 `scenic_type = null` 的SQL条件，导致游乐项目查询不到数据。改为 `.eqIfPresent(scenicType)` 使得 `scenicType=null` 时跳过该条件。

### 改造

```java
// 改造前
.eq(ScenicSpotCoordinateControllerInfo::getScenicType, scenicType)

// 改造后
.eqIfPresent(ScenicSpotCoordinateControllerInfo::getScenicType, scenicType)
```

### 各模块scenicType传参

| 模块 | scenicType参数 | 说明 |
|------|---------------|------|
| 景点 | `reqVO.getScenicType()` 或 `type` | 业务表有scenicType字段 |
| 游乐项目 | `null` | 业务表无scenicType字段，坐标配置记录存amusementType |
| 服务设施 | `reqVO.getScenicType()` 或 `basicInfo.getScenicType()` | 业务表有scenicType字段 |
| 演出节目 | 不使用此方法（使用 `queryCoordinatesByIds` 传主键ID） | 演出导入存的是主键ID |

### 修改文件汇总

| 文件 | 改造内容 |
|------|---------|
| `ScenicSpotCoordinateControllerInfoMapper.java` | `selectByRelationTypeAndIds`：`.eq(scenicType)` → `.eqIfPresent(scenicType)` |
| `AmusementProgramServiceImpl.java` | B端查询address：`queryCoordinatesByRelationIds(1, 2, ...)` → `queryCoordinatesByRelationIds(null, 2, ...)` |

---

## 禁用操作不更新updateTime

### 问题描述

`PerformanceScheduleServiceImpl` 中禁用已开启数据时，使用 `update(new PerformanceSchedule(), wrapper)` 导致 MyBatis Plus 自动填充 `updateTime`/`updater` 字段，使得禁用操作记录了不合理的更新时间。

### 原因

MyBatis Plus 的 `update(entity, wrapper)` 方法在 `entity` 非 null 时会调用 `MetaObjectHandler.updateFill()` 自动填充字段。传入 `new PerformanceSchedule()` 会触发自动填充。

### 修复

```java
// 改造前（触发自动填充）
performanceScheduleMapper.update(new PerformanceSchedule(), new LambdaUpdateWrapper<>(...)
    .set(PerformanceSchedule::getIsStart, 0));

// 改造后（不触发自动填充，只执行wrapper中的.set()）
performanceScheduleMapper.update(null, new LambdaUpdateWrapper<>(...)
    .set(PerformanceSchedule::getIsStart, 0));
```

### 修改位置

| 文件 | 位置 | 说明 |
|------|------|------|
| `PerformanceScheduleServiceImpl.java` | Excel导入禁用分支 | `new PerformanceSchedule()` → `null` |
| `PerformanceScheduleServiceImpl.java` | 腾讯文档同步禁用分支 | `new PerformanceSchedule()` → `null` |

---

## beidou 模块（北斗车联网）

### 概述

通过北斗平台 API（`https://c-third.cvimp.com`）调用车辆定位和轨迹数据，提供车辆实时位置、历史轨迹、报警明细查询。

### 认证机制

- **签名算法**：HMAC-SHA256
- **签名内容**：`Nonce + Timestamp + Method + URI + SHA256(Body) + AccessKeyId`，换行符分隔
- **加密算法**：AES/ECB/PKCS5Padding，密钥为 AccessKeySecret
- **防重放**：Timestamp 13位毫秒时间戳
- **响应解密**：data 字段 AES 解密后为 JSON

### 配置说明

```yaml
yudao:
  beidou:
    base-url: https://c-third.cvimp.com
    access-key-id: d1e3031228e2ac68255337e2fa6d3d8b
    access-key-secret: 6fe62ae72e536f41826ebfc980cf786a
    enabled: true
```

### 核心功能

| 接口 | 路径 | 说明 |
|------|------|------|
| 车辆最后位置 | `POST /admin-api/system/beidou/vehicleLastLocation` | 查询车辆实时位置、速度、在线状态、里程等 |
| 历史轨迹 | `POST /admin-api/system/beidou/vehicleTrajectory` | 时间范围内GPS轨迹点列表 |
| 报警明细 | `POST /admin-api/system/beidou/alarmDetail` | 车辆报警记录（需开通权限） |

### 业务特点

- **免登录**：使用 `@PermitAll` + `@TenantIgnore` 注解（测试用途）
- **启用开关**：`config.isEnabled()` 检查，未启用时返回空数据
- **HTTP客户端**：OkHttp（与 TencentDocsUtils 一致）
- **车牌颜色编码**：1-蓝色，2-黄色

### VehicleLastLocationRespVO 主要字段

| 字段 | 类型 | 说明 |
|------|------|------|
| vehiclePlateNumber | String | 车牌号 |
| lnglat.lon / lat | Double | 经纬度（GPS未定位时为0.0） |
| address | String | 地址描述 |
| gpsSpeed | Integer | GPS速度(km/h) |
| onlineStatusVal | String | 在线状态："1"-在线，"2"-离线 |
| direction | String | 方向（北/南/东/西） |
| directionValue | Integer | 方向角度(0-360) |
| altitude | Integer | 海拔(米) |
| vehicleMileage | Double | 累计里程(km) |
| companyName | String | 所属公司 |
| vehicleTypeLabel | String | 车辆类型 |
| simCard | String | SIM卡号 |

### VehicleTrajectoryRespVO 主要字段

| 字段 | 类型 | 说明 |
|------|------|------|
| eventDateTime | String | 事件时间 |
| lngLatStr | String | 经纬度 "lon,lat" |
| address | String | 地址 |
| gpsSpeed | Integer | GPS速度(km/h) |
| direction | String | 方向 |

### 文件结构

```
util/beidou/
├── BeidouVehicleConfig.java          # @ConfigurationProperties(prefix="yudao.beidou")
├── SecureAuthUtil.java               # HMAC-SHA256签名 + OkHttp POST
├── AesEnDecryptUtils.java            # AES/ECB/PKCS5Padding加解密
└── BeidouVehicleUtils.java           # 3个API封装 + 3个VO内部类(VehicleTrajectoryData/VehicleLastLocationData/AlarmDetailData/LngLat)

controller/admin/beidou/
├── BeidouVehicleController.java      # 测试控制器(@PermitAll + @TenantIgnore)
└── vo/
    ├── VehicleLastLocationReqVO.java
    ├── VehicleLastLocationRespVO.java
    ├── VehicleTrajectoryReqVO.java
    ├── VehicleTrajectoryRespVO.java
    ├── AlarmDetailReqVO.java
    └── AlarmDetailRespVO.java

service/beidou/
├── BeidouVehicleService.java
└── impl/BeidouVehicleServiceImpl.java
```

### 测试数据

| 车牌号 | 颜色 | 公司 |
|--------|------|------|
| 底90057 | 黄色(2) | 大理洱海生态廊道 |
| 底20034 | 蓝色(1) | 大理洱海生态廊道 |

---

## sightseeing 模块（观光车路线管理）

### 数据结构

| 表名 | 说明 |
|------|------|
| `sightseeing_car_route` | 路线主表 |

### 数据库字段

| 字段 | 类型 | 说明 |
|------|------|------|
| id | BIGSERIAL | 主键 |
| route_name | VARCHAR(30) NOT NULL | 路线名称（同租户唯一） |
| station_ids | JSONB | 路线站点（shopping_facility_basic_info.id 有序数组） |
| operational_status | BOOLEAN | 运营状态（true=运营中，false=暂停运营） |
| operating_start_time | VARCHAR(10) | 运营开始时间 |
| operating_end_time | VARCHAR(10) | 运营结束时间 |
| departure_frequency | VARCHAR(30) | 发车频率 |
| ticket_price | VARCHAR(50) | 票价信息（纯文本，如"20元/人"） |
| tenant_id | BIGINT | 租户ID |

站点来源：`shopping_facility_basic_info` 中 `service_facility_type = 3`（字典值，label="观光车站点"）的设施。

### 核心功能

| 接口 | 方法 | 路径 | 说明 |
|------|------|------|------|
| 分页列表 | POST | `/admin-api/system/sightseeing/car-route/page` | 分页查询（支持routeName模糊搜索） |
| 新增 | POST | `/admin-api/system/sightseeing/car-route/create` | 新增路线 |
| 编辑 | POST | `/admin-api/system/sightseeing/car-route/update` | 编辑路线 |
| 删除 | GET | `/admin-api/system/sightseeing/car-route/delete?id=` | 删除路线 |
| 详情 | GET | `/admin-api/system/sightseeing/car-route/detail?id=` | 详情（含站点完整信息） |
| 站点列表 | GET | `/admin-api/system/sightseeing/car-route/stations` | 可选站点列表 |
| 导出 | POST | `/admin-api/system/sightseeing/car-route/export` | 导出Excel（routeName筛选、6列） |

### 业务特点

- **多租户隔离**（继承 TenantBaseDO）
- **软删除机制**（deleted 字段）
- **JSONB存储**：station_ids 使用 `@TableField(typeHandler = JsonbListTypeHandler.class)` 存储站点ID有序数组
- **名称唯一**：同租户下路线名称不允许重复
- **站点关联**：详情接口关联 `shopping_facility_basic_info` 返回站点名称和经纬度
- **顺序保持**：详情中站点按 station_ids 传入顺序排列（Map索引保证）

### 站点查询逻辑

1. 通过 `dictDataService.getDictDataListByDictType("service_facility_type")` 获取字典列表
2. 筛选 `label = "观光车站点"` 的条目，获取其 `value`
3. 根据 value 查询 `shopping_facility_basic_info`（status=1, deleted=0）

### VO 字段

**SightseeingCarRouteSaveReqVO**:
- 路线名称、站点ID数组、运营状态、运营时间、发车频率、票价

**SightseeingCarRouteDetailRespVO**:
- 基础信息 + 站点详情列表（SightseeingStationVO：id/stationName/longitude/latitude）

**SightseeingCarRouteExportVO**（6列）:
- routeName、operationalStatusText（运营中/暂停运营）、operatingStartTime、operatingEndTime、departureFrequency、ticketPrice

**SightseeingStationVO**:
- id、stationName、longitude、latitude

### 文件结构

```
controller/admin/sightseeing/
├── SightseeingCarRouteController.java
└── vo/
    ├── SightseeingCarRoutePageReqVO.java
    ├── SightseeingCarRoutePageRespVO.java
    ├── SightseeingCarRouteSaveReqVO.java
    ├── SightseeingCarRouteDetailRespVO.java
    ├── SightseeingCarRouteExportReqVO.java
    ├── SightseeingCarRouteExportVO.java
    └── SightseeingStationVO.java

service/sightseeing/
├── SightseeingCarRouteService.java
└── impl/SightseeingCarRouteServiceImpl.java

dal/dataobject/sightseeing/
└── SightseeingCarRouteDO.java

dal/mysql/sightseeing/
└── SightseeingCarRouteMapper.java
```

### Flyway 迁移

`V9__sightseeing_car_route.sql` — 创建 sightseeing_car_route 表

### 错误码

| 错误码 | 说明 |
|--------|------|
| 1_002_033_000 | 观光车路线不存在 |
| 1_002_033_001 | 路线名称已存在 |

---

## sightseeing 模块（观光车车辆管理）

### 数据结构

| 表名 | 说明 |
|------|------|
| `sightseeing_car_vehicle` | 车辆主表（车牌、颜色、运营状态、运营时间等） |
| `sightseeing_car_vehicle_file_info` | 车辆文件信息表（图片、视频） |

### sightseeing_car_vehicle 字段

| 字段 | 类型 | 说明 |
|------|------|------|
| id | BIGSERIAL | 主键 |
| plate_number | VARCHAR(20) NOT NULL | 车牌号（同租户唯一） |
| plate_color | INTEGER | 车牌颜色（字典：plate_color，1=蓝色,2=黄色,3=黑色...） |
| operational_status | BOOLEAN | 运营状态（true=运营中，false=暂停运营） |
| operating_start_time | VARCHAR(10) | 运营开始时间 |
| operating_end_time | VARCHAR(10) | 运营结束时间 |

### sightseeing_car_vehicle_file_info 字段

| 字段 | 类型 | 说明 |
|------|------|------|
| id | BIGSERIAL | 主键 |
| vehicle_id | BIGINT | 车辆ID |
| file_type | INTEGER | 1=图片，2=视频 |
| sort_number | INTEGER | 排序序号 |
| file_name | VARCHAR(255) | 文件名 |
| file_path | TEXT | OSS URL |
| status | INTEGER | 0=禁用，1=启用 |

### 核心功能

| 接口 | 方法 | 路径 | 说明 |
|------|------|------|------|
| 文件上传 | POST | `.../car-vehicle/fileUpload` | OSS文件上传，返回 {name, url} |
| 分页列表 | POST | `.../car-vehicle/page` | 分页查询（plateNumber模糊搜索） |
| 新增 | POST | `.../car-vehicle/create` | 新增车辆（含图片/视频） |
| 编辑 | POST | `.../car-vehicle/update` | 编辑车辆（先软删旧文件再插入新文件） |
| 删除 | GET | `.../car-vehicle/delete?id=` | 删除车辆 |
| 详情 | GET | `.../car-vehicle/detail?id=` | 详情（含图片/视频{id,name,url}） |
| 导出 | POST | `.../car-vehicle/export` | 导出Excel（FastExcel注解模式，5列） |
| 腾讯文档同步 | POST | `.../car-vehicle/syncFromTencentDocs?fileId=` | 从腾讯文档爬取车辆数据（解析text+select类型cellValue），导入结果Excel上传OSS |

### 业务特点

- **多租户隔离**（继承 TenantBaseDO）
- **车牌号唯一**：同租户下车牌号不允许重复
- **文件上传**：两步式（先上传OSS获取URL → 提交表单时保存到文件信息表），同景点模块
- **文件更新**：编辑时软删除旧文件（status=0）再插入新文件
- **导出**：FastExcel `@ExcelProperty` 注解，同上框架 `ExcelUtils.write()`
- **车牌颜色字典**：列表/详情/导出中的 `plateColorText` 通过 `dictDataService.getDictData("plate_color", String.valueOf(plateColor)).getLabel()` 获取，字典值：1=蓝色,2=黄色,3=黑色,4=白色,5=绿色,6=黄绿色,7=渐变绿色,8=渐变蓝色

### 文件结构

```
controller/admin/sightseeing/
├── SightseeingCarVehicleController.java
└── vo/
    ├── SightseeingCarVehiclePageReqVO.java
    ├── SightseeingCarVehiclePageRespVO.java
    ├── SightseeingCarVehicleSaveReqVO.java
    ├── SightseeingCarVehicleDetailRespVO.java
    ├── SightseeingCarVehicleExportReqVO.java
    └── SightseeingCarVehicleExportVO.java

service/sightseeing/vehicle/
├── SightseeingCarVehicleService.java
└── impl/SightseeingCarVehicleServiceImpl.java

dal/dataobject/sightseeing/
├── SightseeingCarVehicleDO.java
└── SightseeingCarVehicleFileInfoDO.java

dal/mysql/sightseeing/
├── SightseeingCarVehicleMapper.java
└── SightseeingCarVehicleFileInfoMapper.java
```

### Flyway 迁移

`V10__sightseeing_car_vehicle.sql` — 创建 sightseeing_car_vehicle + sightseeing_car_vehicle_file_info 表

### VO 关键字段

| VO | 字段 | 说明 |
|----|------|------|
| PageRespVO | plateColor | 车牌颜色值(1/2/3...) |
| PageRespVO | plateColorText | 车牌颜色文本(字典获取，"蓝色"/"黄色") |
| DetailRespVO | plateColorText | 同上 |
| ExportVO | plateColorText | 同上（导出列名"车牌颜色"） |

plateColorText 取值方式：
```java
private String getPlateColorText(Integer plateColor) {
    if (plateColor == null) return null;
    DictDataDO dictData = dictDataService.getDictData("plate_color", String.valueOf(plateColor));
    return dictData != null ? dictData.getLabel() : null;
}
```

### 错误码

| 错误码 | 说明 |
|--------|------|
| 1_002_034_000 | 观光车车辆不存在 |
| 1_002_034_001 | 车牌号已存在 |

---

## H5 实时公交模块

### 概述

为 H5 前端提供观光车实时位置、到站时间服务。数据由 `BusRealtimeRefreshJob` 定时从北斗车联网 API 拉取并写入 Redis，H5 接口纯读缓存。

| 组件 | 说明 |
|------|------|
| 数据源 | 北斗 `getVehicleTrajectory`（2分钟轨迹 + 移动方向） |
| 缓存 | Redis，TTL 130s，定时任务每 2 分钟刷新 |
| 租户 | `/realtime` 和 `/all` 通过 `getScenicTypeFirstPart` 动态解析；定时任务固定 tenant_id=128 |
| 限流 | `@RateLimiter(count=10, SECONDS, ClientIpRateLimiterKeyResolver)` 每 IP ≤10 QPS |

### 接口

| 接口 | 路径 | 说明 |
|------|------|------|
| 路线查询 | `GET /app-api/system/bus/routes?stationId=&scenicType=` | 站点所属路线 + 全线站点（同一站可属多条路线） |
| 站点查询 | `GET /app-api/system/bus/realtime?stationId=&scenicType=&direction=` 或 `?routeId=&scenicType=&direction=` | 指定站点的最近 2 班车 + 路线全部车辆进度条；也可传 routeId 直接匹配路线 |
| 全部查询 | `GET /app-api/system/bus/all?scenicType=` | 租户下所有车辆实时位置、ETA、所属路线 |

### Redis 结构

| Key | 数据 | TTL | 写方 |
|-----|------|-----|------|
| `bus:realtime:{tid}:{rid}:{direction}` | BusRealtimeRespVO JSON | 40s | Job |
| `bus:all:{tid}` | List\<BusAllRealtimeRespVO\> JSON | 40s | Job（聚合） |
| `bus:offline:{plateNumber}` | 离线计数器 | 5min | Job |

### BusRealtimeRefreshJob（Quartz）

> **当前状态：已停用**（`infra_job` id=36 status=2 STOP，`qrtz_*` 表已清理）。重启后不会自动运行。如需恢复，调用 `POST /admin-api/infra/job/sync` 后将 status 改为 1。

- 每 20s 执行一次，分 10 批并发调 BeiDou（QPS≤10，批次间隔 1s）
- 离线处理：连续 3 次 GPS=(0,0) → Redis 标记 5 分钟 → 跳过后续查询
- Segment 匹配：三角判断法（d1+d2≈segDist，误差 ≤50m）+ GPS 漂移回退最近站
- 进度 = d1 / segDist，ETA = 剩余距离 / (max(gpsSpeed, 10) × 1000/60)
- 聚合：写完 route-level key 后，额外拼接 `bus:all:{tid}` 供 `/all` 接口使用
- `@TenantIgnore` 防租户拦截器干扰，`@PreDestroy` 关闭线程池
- **运营时间过滤**：`queryActiveVehicles()` 使用 `LocalTime.now()` 检查每辆车的 `[operatingStartTime, operatingEndTime]` 范围，不在时段内的车辆不调北斗接口，节省 API 调用

### H5 服务逻辑

- **GPS匹配代替routeId**：Job 不再从 vehicle 表读取 routeId，改为遍历所有运营路线 × 方向，用 GPS 坐标 + bearing 匹配路线段和行驶方向
- `/realtime`：支持 `routeId` 直接匹配路线，也支持 `stationId` 自动匹配路线 → 读 `bus:realtime` → 按方向解析站序列 → 对每辆车计算 `stationsAway`/`distanceMeters`/`arrivingInMinutes` → 按 `stationsAway` 排序取前 2 班。响应中新增 `stations` 字段（全线站点信息）
  - `stationsAway = targetIdx - busSegIdx`（含目标站的剩余站点数；`busSegIdx` 为车辆已驶离的 fromStation 索引）；已驶离/驶过目标站的车（`stationsAway <= 0`）被过滤，`upcomingBuses` 取有效车辆前 2 班，不足时返回实际数量
- `/routes`：读 DB（`sightseeing_car_route`）→ 找出包含 `stationId` 的所有路线 → 返回路线 + 全线站点信息（名称/坐标）
- `/all`：读 `bus:all` → 直接返回平铺列表
- `etaNextStationMinutes` (all) vs `arrivingInMinutes` (realtime)：前者为到下一站的段级 ETA，后者为到用户查询站的站级 ETA（可能跨多站）

### 文件结构

```
controller/app/bus/
├── H5BusController.java
└── vo/
    ├── BusRealtimeReqVO.java          # { stationId/scenicType/direction/routeId }
    ├── BusRealtimeRespVO.java         # { routeName, direction, stations[], upcomingBuses[], busesOnRoute[] }
    ├── BusAllRealtimeReqVO.java       # { scenicType }
    ├── BusAllRealtimeRespVO.java      # 14 个平铺字段
    └── BusRouteInfoRespVO.java        # { routeId, routeName, stations[] }

service/bus/
├── BusRealtimeService.java
└── impl/BusRealtimeServiceImpl.java   # 读 Redis + 匹配路线 + ETA 计算

job/
└── BusRealtimeRefreshJob.java         # Quartz 定时任务

dal/redis/h5/bus/
└── BusRealtimeCacheDAO.java            # Redis 读写

dal/redis/
└── RedisKeyConstants.java             # BUS_REALTIME / BUS_OFFLINE_COUNT / BUS_ALL
```

### VO 关键字段

**BusRealtimeRespVO.UpcomingBusVO**:
- plateNumber/plateColor/plateColorText、arrivingInMinutes、distanceMeters、stationsAway、segmentProgress、fromStation/toStation

**BusRealtimeRespVO.BusOnRouteVO**:
- 同上 + longitude、latitude、gpsSpeed、direction、segmentDistanceMeters

**BusRealtimeRespVO.SightseeingStationVO**（响应中 `stations` 字段）:
- stationId、stationName、longitude、latitude

**BusRouteInfoRespVO**:
- routeId、routeName、stations(List\<StationVO\>: stationId/stationName/longitude/latitude)

**BusAllRealtimeRespVO**:
- plateNumber/plateColor/plateColorText、longitude、latitude、gpsSpeed、heading、routeName、routeDirection、fromStation、toStation、segmentProgress、etaNextStationMinutes

### 漏洞修复记录

| # | 修复 | 位置 | 说明 |
|---|------|------|------|
| 1 | 离线双重检测 | Job | `lon == 0.0 \|\| lat == 0.0` |
| 2 | gpsSpeed NPE | Job | `getGpsSpeed() != null ? : 0` |
| 3 | segment null NPE | Service | `segmentProgress == null → continue` |
| 4 | `@TenantIgnore` | Job | 防止租户拦截器干扰 |
| 5 | API 超时 | Job | `fetchBatch.get(20, SECONDS)` |
| 6 | `@RateLimiter` | Controller | 每 IP ≤10 QPS |
| 7 | direction 白名单 | ReqVO | `@Pattern("^(forward\|reverse)$")` |
| 8 | scenicType null guard | Service | `if (tenantId == null) return null` |
| 9 | `@PreDestroy` | Job | `executor.shutdown()` |
| 10 | protection 依赖 | pom.xml | `yudao-spring-boot-starter-protection` |
| 11 | GPS轨迹代替单点 | Job | `lastLocation` → `trajectory`（含移动方向，用于方向仲裁） |
| 12 | calculateBearing null guard | Job | `if (station.lat/lng == null) continue` |
| 13 | parseCoordinate try-catch | Job | 防北斗返回异常坐标导 NumberFormatException |
| 14 | updateCarRouteStatus race condition | Route Service | `updateById(existing)` → `update(null, wrapper.set(...))` |
| 15 | OSS文件类型白名单 + 限流 | OSSUtil | 白名单校验 + Guava RateLimiter(10 QPS) |
| 16 | 运营时间过滤 | Job | `queryActiveVehicles()` 加 `LocalTime.now()` 过滤，非运营时段不调北斗 |
| 17 | Redis TTL 40s→130s | CacheDAO | `EXPIRE_SECONDS` 改为130s，匹配2分钟Job周期 |
| 18 | `onlineStatusVal` 类型修复 | BeidouVehicleUtils | `Integer` → `String`，Jackson反序列化北斗API返回的字符串 `"2"` |
| 19 | 离线车辆过滤 | Job | `onlineStatusVal=="2"` + `lnglat==0.0` 时跳过`lngLatStr`回退，不走缓存默认坐标 |
| 20 | `lngLatStr` 字段映射 | BeidouVehicleUtils | +`lngLatStr` 字段，`lnglat=0,0` 时回退解析字符串坐标 |
| 21 | 缓存回退 + 速度衰减 | Job | 北斗无数据时查`bus:lastloc`缓存，连续N次无数据速度×0.7/0.4/0.1 → 跳过 |

### 部署

需在 `infra_job` 表注册定时任务（无 tenant_id 字段、需自增 id）：
```sql
INSERT INTO infra_job (id, name, handler_name, handler_param, cron_expression, status, creator, create_time, updater, update_time)
VALUES (nextval('infra_job_id_seq'), '实时公交刷新任务', 'busRealtimeRefreshJob', '', '0/20 * * * * ?', 0, '1', NOW(), '1', NOW());
```
status=0(INIT)，应用重启后 Quartz 自动注册调度。

### 停用状态（当前）

BusRealtimeRefreshJob（id=36）已手动停用，防止本地开发时频繁调用北斗 API 占用资源。

**已执行的数据库操作**：
```sql
-- 1. 停止 Job
UPDATE infra_job SET status = 2 WHERE id = 36;

-- 2. 清理 Quartz 表（防止重启后自动恢复）
DELETE FROM qrtz_cron_triggers WHERE TRIGGER_NAME = 'busRealtimeRefreshJob' AND TRIGGER_GROUP = 'DEFAULT';
DELETE FROM qrtz_triggers WHERE TRIGGER_NAME = 'busRealtimeRefreshJob' AND TRIGGER_GROUP = 'DEFAULT';
DELETE FROM qrtz_job_details WHERE JOB_NAME = 'busRealtimeRefreshJob' AND JOB_GROUP = 'DEFAULT';
```

**恢复方式**：将 `infra_job` status 改回 1，然后调用 `POST /admin-api/infra/job/sync` 重新注册到 Quartz。

**注意：** `application-local.yaml` 第9行已注释掉 `QuartzAutoConfiguration` 排除配置（临时启用以测试新 Job），本地开发环境 Quartz 现已启用。如需恢复默认（禁用 Quartz），取消注释该行即可。

---

## 获取未来2小时演出节目

### 概述

为 H5 端提供未来 2 小时内即将开场的演出节目查询接口，返回节目 ID、节目名称、演出时间列表（按时间排序）。

### 接口说明

| 项目 | 说明 |
|------|------|
| **接口路径** | `POST /app-api/system/windowTheWorldData/getUpcomingPerformances` |
| **Controller** | `WindowTheWorldController.java:95` |
| **Service** | `WindowTheWorldDataService.getUpcomingPerformances()` |
| **ServiceImpl** | `WindowTheWorldDataServiceImpl.java:2208` |
| **认证** | `@PermitAll` 免登录 |
| **租户** | `@TenantIgnore` 跳过租户隔离 |

### 请求参数

**UpcomingPerformanceReqVO**:

| 字段 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| scenicType | Integer | 否 | 1 | 景区类型（1=世界之窗） |

### 响应参数

**UpcomingPerformanceRespVO**:

| 字段 | 类型 | 说明 |
|------|------|------|
| programId | Integer | 节目ID |
| programName | String | 节目名称 |
| time | String | 演出时间（HH:mm 格式） |

响应为数组，按时间升序排列，同一节目多个时段会展开为多条记录。

### 核心业务逻辑

#### 流程图

```
请求 → scenicType(默认1)
  ↓
查询 performance_schedule 表：scenicType=? AND deleted=0 AND isStart=1 AND isArchive=0 AND useTimeStart<=今天 AND useTimeEnd>=今天
  ↓
查询 performance_schedule_detail 表：scheduleIds IN (...) AND deleted=0
  ↓
获取今日中文星期（getChineseWeekDay）和日期字符串
  ↓
过滤匹配今日的节目（isDateMatch）：
  ├── performanceDateFormat=1（按星期）：byWeek 包含今日中文星期
  └── performanceDateFormat=2（按日期）：byDateStart 包含今日日期字符串
  ↓
提取每个节目的所有时段（extractAllTimeSlots→addTimeValues）
  ↓
过滤未来2小时（isTimeInRange）：
  └── time >= now AND time <= now+2hours
  ↓
查询节目名称（performance_program_basic_info 表）
  ↓
去重、排序、构建结果返回
```

#### 关键步骤

##### 1. 查询已启用的演出时间表

```sql
SELECT * FROM performance_schedule
WHERE scenic_type = #{scenicType}
  AND deleted = 0
  AND is_start = 1        -- 已启用
  AND is_archive = 0       -- 未归档
  AND use_time_start <= #{today}  -- 开始时间 <= 今天（新增）
  AND use_time_end >= #{today}    -- 结束时间 >= 今天（新增）
```

##### 2. 日期匹配（isDateMatch）

```java
private boolean isDateMatch(PerformanceScheduleDetail detail, String todayCn, String todayStr) {
    // performanceDateFormat=1: 按星期匹配（如"周一,周三"）
    if (detail.getPerformanceDateFormat() == 1 && detail.getByWeek() != null) {
        return detail.getByWeek().contains(todayCn);
    }
    // performanceDateFormat=2: 按日期匹配（如"2025-11-25,2025-11-27"）
    if (detail.getPerformanceDateFormat() == 2 && detail.getByDateStart() != null) {
        return detail.getByDateStart().contains(todayStr);
    }
    return false;
}
```

##### 3. 时间范围过滤（isTimeInRange）

```java
private boolean isTimeInRange(String timeStr, LocalTime now, LocalTime twoHoursLater) {
    LocalTime t = LocalTime.parse(timeStr, DateTimeFormatter.ofPattern("HH:mm"));
    return !t.isBefore(now) && !t.isAfter(twoHoursLater);
}
```

##### 4. 时段提取（extractAllTimeSlots）

从 `PerformanceScheduleDetail` 的 `beforeTwelve`、`thirteen`、`fourteen`...`twentyAfter` 字段中提取逗号分隔的时间字符串。

##### 5. 响应构建

```
对每个节目：
  ├── 节目ID、节目名称
  └── 展开为多条记录：每个时段一条
结果按 time 升序排列
```

### 返回示例

```json
[
  {"programId": 101, "programName": "升国旗仪式", "time": "09:00"},
  {"programId": 102, "programName": "哈卡战舞",   "time": "09:30"},
  {"programId": 101, "programName": "升国旗仪式", "time": "10:00"},
  {"programId": 103, "programName": "歌舞表演",   "time": "10:30"}
]
```

### 文件位置

| 文件 | 说明 |
|------|------|
| `WindowTheWorldController.java` | 控制器入口（Line 95-104） |
| `WindowTheWorldDataService.java` | 接口定义（Line 68-73） |
| `WindowTheWorldDataServiceImpl.java` | 核心实现（Line 2208-2378） |
| `UpcomingPerformanceReqVO.java` | 请求 VO |
| `UpcomingPerformanceRespVO.java` | 响应 VO |

### BUG修复记录

#### 时间范围过滤缺失修复（2026-07-13）

**问题**：查询演出时间表时未检查 `useTimeStart`/`useTimeEnd` 时间范围，导致已过期的演出时间表（如时间范围为07.01-07.12，在07.13调用时）仍被查出。若详情按星期匹配（performanceDateFormat=1），会返回不应返回的演出数据。

**根因**：查询条件只检查了 `isStart=1`（已启用）和 `isArchive=0`（未归档），未校验当前日期是否在演出时间表的有效时间范围内。

**修复**：查询条件增加两个过滤条件：
```java
Date todayDate = Date.from(today.atStartOfDay(ZoneId.systemDefault()).toInstant());

.le(PerformanceSchedule::getUseTimeStart, todayDate)   // 开始时间 <= 今天
.ge(PerformanceSchedule::getUseTimeEnd, todayDate)      // 结束时间 >= 今天
```

**影响**：仅影响 `getUpcomingPerformances` 接口，其他接口不受影响。

---

## 沙坡头租户演出节目坐标转换跳过（已完成）

### 概述

沙坡头景区（租户ID=130）的 H5 端只使用高德地图，要求所有模块统一使用 GCJ-02 坐标系。本次改造**仅针对演出节目模块**，在新增/修改演出节目地点（customLocations）时跳过 GCJ-02 → WGS-84 转换，直接将原始 GCJ-02 存入坐标配置表；B 端查询时也跳过 WGS-84 → GCJ-02 反向转换，避免二次偏移。

### 背景

项目默认坐标系策略（见"坐标系双向同步改造"章节）：
- 业务表存 GCJ-02（供 B 端高德地图）
- 坐标配置表存 WGS-84（供 H5 端）

沙坡头景区 H5 端只使用高德地图（需 GCJ-02），若仍按默认策略存 WGS-84，H5 端拿到的是 WGS-84，与高德地图不匹配。因此沙坡头租户需要**全链路使用 GCJ-02**，不做任何转换。

本次按需求确认**仅调整演出节目模块**，其他模块（景点/游乐/购物）暂不调整。

### 租户常量

**新建文件**：`enums/common/ScenicTenantConstants.java`

```java
public class ScenicTenantConstants {
    /**
     * 沙坡头景区租户 ID
     * 该租户下所有模块统一使用 GCJ-02 坐标系，不进行 GCJ-02 ↔ WGS-84 转换。
     */
    public static final Long SHAPOTOU_TENANT_ID = 130L;
}
```

### 改造点

#### 改动1：写入时跳过转换

**文件**：`ScenicSpotCoordinateServiceImpl.java`
**位置**：`batchAddCustomLocations` 方法（L654）

**改造前**：所有租户都调用 `CoordinateTransformUtils.gcj02ToWgs84` 转换后存储。

**改造后**：通过 `TenantContextHolder.getTenantId()` 判断，租户=130 时跳过转换：

```java
Long tenantId = TenantContextHolder.getTenantId();
boolean skipTransform = ScenicTenantConstants.SHAPOTOU_TENANT_ID.equals(tenantId);

for (CustomLocationVO location : customLocations) {
    double gcjLng = location.getLongitude();
    double gcjLat = location.getLatitude();

    BigDecimal storeLongitude;
    BigDecimal storeLatitude;
    if (skipTransform) {
        // 沙坡头租户：不做坐标转换，直接存 GCJ-02
        storeLongitude = BigDecimal.valueOf(gcjLng);
        storeLatitude = BigDecimal.valueOf(gcjLat);
    } else {
        // 其他租户：GCJ-02 转 WGS-84 后存储
        double[] wgs84 = CoordinateTransformUtils.gcj02ToWgs84(gcjLng, gcjLat);
        storeLongitude = BigDecimal.valueOf(wgs84[0]);
        storeLatitude = BigDecimal.valueOf(wgs84[1]);
    }

    // 高德API要求 GCJ-02，两个分支均传原始 GCJ-02（无需调整）
    String address = geocodeUtils.getAddressByCoordinate(gcjLng, gcjLat);
    // ...
}
```

#### 改动2：B端查询时跳过反向转换

**文件**：`PerformanceProgramServiceImpl.java`
**位置**：`buildPerformanceProgramResponse` 方法（L277）

**改造前**：从坐标配置表读出 WGS-84 后，统一调用 `wgs84ToGcj02` 转回 GCJ-02 返回 B 端。

**改造后**：沙坡头租户的坐标配置表存的已是 GCJ-02，直接返回原值，避免二次偏移：

```java
Long tenantId = TenantContextHolder.getTenantId();
boolean skipTransform = ScenicTenantConstants.SHAPOTOU_TENANT_ID.equals(tenantId);

if (coord.getLongitude() != null && coord.getLatitude() != null) {
    if (skipTransform) {
        // 沙坡头租户：坐标配置表存的是 GCJ-02，直接返回
        vo.setLongitude(coord.getLongitude());
        vo.setLatitude(coord.getLatitude());
    } else {
        // 其他租户：坐标配置表存的是 WGS-84，转回 GCJ-02 给 B 端高德地图
        double[] gcj02 = CoordinateTransformUtils.wgs84ToGcj02(...);
        vo.setLongitude(BigDecimal.valueOf(gcj02[0]));
        vo.setLatitude(BigDecimal.valueOf(gcj02[1]));
    }
}
```

### 坐标流转对照

| 租户 | 写入坐标配置表 | B端查询返回 | H5查询返回 |
|------|--------------|-----------|-----------|
| 130（沙坡头） | GCJ-02（不转换） | GCJ-02（不转换） | GCJ-02（高德H5适配） |
| 其他 | GCJ-02 → WGS-84 | WGS-84 → GCJ-02 | WGS-84 |

### H5端：无需改动

`WindowTheWorldDataServiceImpl` 查询坐标配置表时本就不做转换，直接返回原值。沙坡头会直接拿到 GCJ-02，正好适配高德地图 H5。

### 影响范围

- 只影响演出节目模块（`batchAddCustomLocations` 被 `PerformanceProgramServiceImpl` 调用，relationType=4）
- 景点、游乐、购物模块不受影响（仍走 `syncAddCoordinate` 等其他方法，保持 WGS-84 策略）
- 沙坡头若后续需要全模块统一 GCJ-02，再扩展 `ScenicTenantConstants` 的使用范围即可

### 修改文件汇总

| 文件 | 修改内容 |
|------|---------|
| `enums/common/ScenicTenantConstants.java` | 新建：沙坡头租户ID常量 130L |
| `ScenicSpotCoordinateServiceImpl.java` | `batchAddCustomLocations`：增加租户判断，130时跳过 `gcj02ToWgs84` |
| `PerformanceProgramServiceImpl.java` | `buildPerformanceProgramResponse`：增加租户判断，130时跳过 `wgs84ToGcj02` |

### 测试建议

- 用 tenant-id=130 账号新增/修改带 `customLocations` 的演出节目，对比高德地图标点位置与录入位置是否一致

---

## pointSearch 模块（全点位搜索 H5）

### 功能概述

App/H5 端跨表全点位搜索接口，按关键词搜索景区内各类点位（景点讲解/演出节目/游乐/商店/洗手间/服务设施等，具体类型集合因景区而异）。数据采用**懒加载 + Redis 分布式锁防击穿**策略：搜索请求先查 Redis 全量点位索引，未命中时按 tenantId 粒度抢 Redisson 分布式锁，仅持锁请求回源聚合后写缓存；未抢到锁的请求直接返回"服务繁忙，请稍后再试"，不自旋不降级，避免回源并发堆积。

不同景区的点位类型集合、类型文案、甚至数据来源表都不同，通过**策略模式**按租户隔离装载逻辑：每个景区一个 `PointSearchStrategy` 实现类，自报 `getTenantId()`，Service 启动时收集所有策略 Bean 自动注册，新增景区只需新增一个策略实现类。

### 策略模式

| 组件 | 位置 | 职责 |
|------|------|------|
| `PointSearchStrategy` | `service/search/` | 策略接口：`Long getTenantId()` + `List<PointSearchRespVO> loadFromDb(Long tenantId)` |
| `DeTianPointSearchStrategy` | `service/search/impl/` | 德天（131）策略，四类点位：景点讲解/演出节目/商店/洗手间，自带三 mapper 与四个私有 `loadXxx` 装载方法 |
| `SJZCPointSearchStrategy` | `service/search/impl/` | 世界之窗（125）策略，**七类点位**：景点讲解/演出节目/游乐项目/服务设施/餐饮/商店/主题活动；前六类各自私有 `loadXxx`，主题活动委托 `ThemeActivityPointLoader.load(tenantId, typeName, result)`（过滤 status=1 AND is_display=1 AND is_guide_map=1） |
| `DaLiPointSearchStrategy` | `service/search/impl/` | 大理（128）策略，五类点位：游玩点（ScenicSpot）/观光车（type=3）/助力车（type=4）/卫生间（type=2）/服务设施（type=1），后四类同查 shoppingFacility 表，复用一个按 `serviceFacilityType` 参数化的私有装载方法 |
| `SPTPointSearchStrategy` | `service/search/impl/` | 沙坡头（130）策略，四类点位：景点讲解/演出节目/游乐项目/服务设施，自带四 mapper 与四个私有 `loadXxx` 装载方法。无演出排班（对齐 `buildShapotouWindowTheWorldData`），演出节目全量返回 |
| `ShhPointSearchStrategy` | `service/search/impl/` | 松花湖（132）策略，三类点位：景点讲解/游乐项目/服务设施（V34 字典 scenicType=8→租户132） |
| `PointSearchServiceImpl` | `service/search/impl/` | 注入 `List<PointSearchStrategy>`，`@PostConstruct` 按 `getTenantId()` 构建 `Map<Long, PointSearchStrategy>`，`map.get(tenantId)==null` 即不支持该景区 |

> 设计取舍：两策略各自的 `loadXxx` 装载逻辑存在重复（均按 `status=1 + 手动 tenant_id` 查同名表），但未抽公共基类——因不同景区的类型文案、表集合、过滤维度差异较大（德天按 `serviceFacilityType` 拆分商店/洗手间，世界之窗走演出表），保留各自独立实现以避免过度抽象。

> 历史教训：曾因 Service 手写 `Map.of(...)` 把 SJZC 错误映射到 DeTian 策略，导致世界之窗丢失全部演出节目点位、类型文案错乱。改为策略自报租户 + 自动注册后杜绝了此类手工映射错误。

### 数据来源

直接查业务表（不复用 `scenic_spot_coordinate_info` 统一坐标表），仅取点位名称、类型文案、点位ID。两景区的类型集合、数据来源表、过滤维度均不同：

| 租户 | 景区 | 类型文案 → 数据来源表（过滤条件） |
|------|------|----------------------------------|
| 131 | 德天 | 景点讲解 → `scenic_spot_base_info`(status=1) ｜ 演出节目 → `amusement_program_basic_info`(status=1) ｜ 商店 → `shopping_facility_basic_info`(serviceFacilityType=11,status=1) ｜ 洗手间 → `shopping_facility_basic_info`(serviceFacilityType=2,status=1) |
| 125 | 世界之窗 | 景点讲解 → `scenic_spot_base_info`(status=1) ｜ 演出节目 → `performance_program_basic_info`(status=1) ｜ 游乐项目 → `amusement_program_basic_info`(status=1) ｜ 服务设施 → `shopping_facility_basic_info`(status=1) ｜ 餐饮 → `catering_program_basic_info`(status=1) ｜ 商店 → `shop_manage_info`(status=1) ｜ 主题活动 → `theme_activity_basic_info`(status=1 AND is_display=1 AND is_guide_map=1) |
| 130 | 沙坡头 | 景点讲解 → `scenic_spot_base_info`(status=1) ｜ 演出节目 → `performance_program_basic_info`(status=1，无排班全量返回) ｜ 游乐项目 → `amusement_program_basic_info`(status=1) ｜ 服务设施 → `shopping_facility_basic_info`(status=1) |

> 注意：德天的"演出节目"类型实际取自 `amusement_program_basic_info`（游乐表），非演出表；德天无独立演出数据，故复用游乐表并打"演出节目"文案。德天对 `shopping_facility_basic_info` 按 `serviceFacilityType` 拆出"商店(11)"/"洗手间(2)"两类；世界之窗则将该表全部作为"服务设施"返回，不做拆分。

涉及的表与字段：

| 表名 | 名称字段 | 业务ID字段 | DO |
|---------|---------|----------|-----|
| `scenic_spot_base_info` | `spotName` | `spotId` | `ScenicSpotBaseInfo` |
| `amusement_program_basic_info` | `amusementName` | `amusementId` | `AmusementProgramBasicInfo`（带 `@TenantIgnore`） |
| `shopping_facility_basic_info` | `shoppingName` | `shoppingId` | `ShoppingFacilityBasicInfo`（德天按 `serviceFacilityType` 区分商店/洗手间） |
| `performance_program_basic_info` | `performanceName` | `performanceId` | `PerformanceProgramBasicInfo`（仅世界之窗） |

### 核心功能

| 接口 | 方法 | 路径 | 说明 |
|------|------|------|------|
| 全点位搜索 | `POST` | `/system/pointSearch/search` | 按 scenicType 解析 tenantId + keyword 跨表搜索，仅查 Redis |

接口标记 `@PermitAll @TenantIgnore`，无需登录、绕过租户隔离。请求体传 `scenicType`（景点字典类型），Service 调 `amusementRidesService.getScenicTypeFirstPart(scenicType)` 取字典 label 第一段（即租户ID字符串）再 `Long.valueOf` 得到 tenantId。

### Redis 缓存设计

| 项 | 说明 |
|----|------|
| Key 常量 | `RedisKeyConstants.H5_POINT_SEARCH_INDEX = "h5_point_search_index"` |
| Key 格式 | `h5_point_search_index:{tenantId}`（如 `h5_point_search_index:131`） |
| 锁 Key 格式 | `lock:h5:point_search:{tenantId}`（遵循 `lock:h5:{module}:{tenantId}` 规范） |
| Value | `List<PointSearchRespVO>` 的 JSON 数组字符串 |
| 写入工具 | `H5CacheUtils.buildCacheKey` + `JsonUtils.toJsonString` |
| 非空 TTL | `H5CacheUtils.calculateListExpire()`（1800±300s，防雪崩） |
| 空值 TTL | `H5CacheConstants.NULL_LIST_EXPIRE_SECONDS`（120s，`NULL_PLACEHOLDER` 占位防穿透） |
| 锁参数 | `tryLock(LOCK_WAIT_TIME_MS=3s, LOCK_LEASE_TIME_MS=5s)` |

### 懒加载 + 分布式锁流程

```
getIndex(tenantId, dbSupplier):
  1. 快路径读缓存（readCache）
     - 命中 NULL_PLACEHOLDER → 返回空列表
     - 命中正常 JSON → 解析返回
     - 解析异常 → 删除脏缓存，返回 null（继续回源）
  2. 未命中 → Redisson tryLock（按 tenantId 粒度）
     - 拿到锁：
       a. 双重检查缓存（防止前序持锁请求已回源写入）
       b. 回源 dbSupplier.get() 聚合点位表
       c. 写缓存（空值占位 / 随机过期 JSON）
       d. 返回数据
     - 未拿到锁 → 抛 ServiceException("服务繁忙，请稍后再试")
  3. finally：仅当 isHeldByCurrentThread 为真才 unlock
  外层 try-catch(Exception)：Redis/Redisson 异常降级直查 DB；InterruptedException 恢复中断标志
```

### 业务特点

- **懒加载**：首次查询回源并缓存，之后直接查 Redis，TTL 内不再回源
- **分布式锁防击穿**：按 tenantId 粒度加锁，保证同一景区同一时刻只有一个请求回源
- **防穿透**：空结果写 `NULL_PLACEHOLDER` 短 TTL 占位
- **防雪崩**：随机过期时间（1800±300s）
- **降级容错**：Redis 不可用时降级直查 DB，不抛 500
- **策略自动注册**：Service 注入 `List<PointSearchStrategy>`，按 `getTenantId()` 自动构建注册表，新增景区零改动 Service
- **内存模糊匹配**：keyword 在 Java 端 `toLowerCase().contains()` 过滤，不使用 Redis SCAN
- **不分页**：单景区点位百级，返回全量匹配列表

### ⚠️ 多租户隔离关键点

本接口 Controller 标 `@TenantIgnore`，框架在**整条调用链**关闭租户过滤。因此即使景点表、服务设施表继承 `TenantBaseDO`，框架也**不会自动注入 `tenant_id` 条件**。**策略装载助手必须全部手动 `.eq(...::getTenantId, tenantId)`**，否则会混入其他景区数据。查询条件统一为 `status=1 + 手动 tenant_id`（不加 `is_guide_map=1`，保证搜到全部点位）。

### VO 字段

**PointSearchReqVO**:
- `scenicType`（Integer，必填，景区字典类型，德天=7 这类值，其 label 第一段为租户ID）
- `keyword`（String，必填，搜索关键词，@NotBlank）

**PointSearchRespVO**:
- `pointName`（String，点位名称）
- `pointId`（Integer，点位业务ID）
- `typeName`（String，中文类型名，如"景点讲解"/"演出节目"/"商店"/"洗手间"/"游乐项目"/"服务设施"，因景区而异）

### 景区租户白名单

`ScenicTenantConstants` 提供景区租户常量，Service 通过策略注册表自动识别支持的景区（未注册即返回 400 "不支持的景区ID"）：

| 常量 | 值 | 景区 | 坐标系 |
|------|-----|------|--------|
| `SJZC_TENANT_ID` | 125L | 世界之窗 | WGS-84（需 GCJ-02 ↔ WGS-84 转换） |
| `SHAPOTOU_TENANT_ID` | 130L | 沙坡头 | GCJ-02 直通 |
| `DETIAN_TENANT_ID` | 131L | 德天 | 跨境 |
| `SONGHUAHU_TENANT_ID` | 132L | 松花湖 | GCJ-02 直通（全模块） |

> 当前已注册搜索策略的景区共 5 个：世界之窗(125)、大理(128)、沙坡头(130)、德天(131)、松花湖(132)。新增景区只需新增一个 `PointSearchStrategy` 实现类并自报 `getTenantId()`，Service 自动注册。

### 文件结构

```
yudao-module-system/.../
├── controller/app/search/
│   ├── PointSearchController.java
│   └── vo/
│       ├── PointSearchReqVO.java
│       └── PointSearchRespVO.java
├── service/search/
│   ├── PointSearchService.java
│   ├── PointSearchStrategy.java          # 策略接口（getTenantId + loadFromDb）
│   └── impl/
│       ├── PointSearchServiceImpl.java   # List<Strategy> 自动注册
│       ├── DeTianPointSearchStrategy.java
│       ├── SJZCPointSearchStrategy.java
│       ├── DaLiPointSearchStrategy.java
│       └── SPTPointSearchStrategy.java
└── dal/redis/h5/search/
    └── PointSearchCacheDAO.java（extends BaseH5CacheDAO）
```

### 修改文件汇总

| 文件 | 修改内容 |
|------|---------|
| `dal/redis/RedisKeyConstants.java` | 新增 `H5_POINT_SEARCH_INDEX` 常量 |
| `enums/common/ScenicTenantConstants.java` | 新增 `SJZC_TENANT_ID = 125L`（世界之窗，WGS-84） |
| `controller/app/search/PointSearchController.java` | 新建：H5 搜索入口 |
| `controller/app/search/vo/PointSearchReqVO.java` | 新建：请求 VO（scenicType + keyword） |
| `controller/app/search/vo/PointSearchRespVO.java` | 新建：响应 VO（pointName + pointId + typeName） |
| `service/search/PointSearchService.java` | 新建：Service 接口 |
| `service/search/PointSearchStrategy.java` | 新建：策略接口（getTenantId + loadFromDb） |
| `service/search/impl/PointSearchServiceImpl.java` | 新建：List<Strategy> 自动注册 + 内存过滤 + 回源聚合 |
| `service/search/impl/DeTianPointSearchStrategy.java` | 新建：德天策略（131，四类：景点讲解/演出节目/商店/洗手间） |
| `service/search/impl/SJZCPointSearchStrategy.java` | 新建：世界之窗策略（125，四类：景点讲解/演出节目/游乐项目/服务设施） |
| `dal/redis/h5/search/PointSearchCacheDAO.java` | 新建：懒加载 + Redisson 锁缓存 DAO |

### 测试建议

- 清缓存 `DEL h5_point_search_index:131` 后调接口，首次回源写缓存、二次命中
- 并发 50 请求验证仅 1 次回源，未抢锁请求返回"服务繁忙"
- 检查 SQL 日志确认业务表查询都带 `tenant_id=131`（验证手动 tenant 过滤生效）
- 停 Redis 调接口验证降级直查 DB 不报 500
- 传空 keyword 报参数校验错（@NotBlank）；传 keyword 验证模糊匹配
- **SJZC 回归**：用世界之窗 scenicType 调接口，确认返回四类点位（景点讲解/演出节目/游乐项目/服务设施），演出节目取自 performance 表、类型文案正确
- 德天 scenicType 调接口，确认返回四类点位（景点讲解/演出节目/商店/洗手间），商店/洗手间分别对应 shopping 表 serviceFacilityType=11/2
- 传未注册景区的 scenicType，确认返回 400 "不支持的景区ID"

---

## 景点三文简介（德天景区）

### 概述

为德天景区（tenant_id=131）景点新增**三文简介**功能，支持中文、英文、越南语三种语言的简介文件上传和展示。简介文件为 `.docx` 格式，H5 端获取详情时自动预解析为纯文本返回。

### 数据结构变更

#### scenic_spot_file_info 表

新增 `file_type=5`（简介文件），通过 `sort_number` 区分语言：

| file_type | sort_number | 说明 |
|-----------|------------|------|
| 5 | 0 | 中文简介 |
| 5 | 1 | 英文简介 |
| 5 | 2 | 越南语简介 |

### VO 字段

#### B端 VO 新增字段

**ScenicSpotOpReqVO** / **ScenicSpotOpRespVo** 新增：

| 字段 | 类型 | 说明 |
|------|------|------|
| `introductionFileChineseUrl` | Map<String, String> | 中文简介文件（{id, name, url}） |
| `introductionFileEnglishUrl` | Map<String, String> | 英文简介文件 |
| `introductionFileVietnameseUrl` | Map<String, String> | 越南语简介文件 |

#### H5 VO 新增

**WorldWindowScenicSpotDetailDataRespVO** 新增：

| 字段 | 类型 | 说明 |
|------|------|------|
| `introductionList` | List<IntroductionList> | 简介数据列表 |

**IntroductionList 内部类**：

| 字段 | 类型 | 说明 |
|------|------|------|
| `content` | String | 简介内容（docx 预解析文本） |
| `type` | Integer | 简介类型：1=中文, 2=英文, 3=越南语 |

### Service 层改造

#### ScenicSpotServiceImpl

- `saveFileInfo` / `updateFileInfo` 方法新增 `introductionFileChineseUrl`、`introductionFileEnglishUrl`、`introductionFileVietnameseUrl` 参数
- `file_type=5` 的文件通过 `sort_number`（0/1/2）区分语言
- 查询景点详情时，`file_type=5` 的文件按 `sort_number` 分别归入三个 Map 返回

#### WindowTheWorldDataServiceImpl

- H5 景点详情接口新增简介文件解析逻辑
- 从 `scenic_spot_file_info` 查询 `file_type=5` 的文件
- 解析 `.docx` 文件内容为纯文本，构建 `IntroductionList` 返回

### 修改文件汇总

| 文件 | 修改内容 |
|------|---------|
| `ScenicSpotOpReqVO.java` | 新增三个简介文件字段 |
| `ScenicSpotOpRespVo.java` | 新增三个简介文件字段 |
| `WorldWindowScenicSpotDetailDataRespVO.java` | 新增 `IntroductionList` 内部类 + `introductionList` 字段 |
| `ScenicSpotServiceImpl.java` | `saveFileInfo`/`updateFileInfo` 扩展参数；查询详情时处理 `file_type=5` |
| `WindowTheWorldDataServiceImpl.java` | H5 景点详情新增简介文件解析 |

---

## 游乐项目三语简介（德天景区）

### 概述

为游乐项目模块（amusementProgram）新增**三语简介**文件上传功能，实现方式与景点模块（scenicSpot）的三文简介完全一致。B 端新增/修改/查询游乐项目时支持上传中文、英文、越南语三个简介文件（.docx），无需数据库迁移脚本。

### 数据结构

复用 `amusement_program_file_info` 表现有 `file_type` + `sort_id` 字段：

| file_type | sort_id | 说明 |
|-----------|---------|------|
| 5 | 0 | 中文简介 |
| 5 | 1 | 英文简介 |
| 5 | 2 | 越南语简介 |

### VO 字段

**AmusementProgramOpReqVO** / **AmusementProgramOpRespVO** 新增：

| 字段 | 类型 | 说明 |
|------|------|------|
| `introductionFileChineseUrl` | Map<String, String> | 中文简介文件（{id, name, url}） |
| `introductionFileEnglishUrl` | Map<String, String> | 英文简介文件 |
| `introductionFileVietnameseUrl` | Map<String, String> | 越南语简介文件 |

### Service 层改造（AmusementProgramServiceImpl）

- `saveFileInfo` / `updateFileInfo` 方法新增 `introductionFileChineseUrl`、`introductionFileEnglishUrl`、`introductionFileVietnameseUrl` 参数
- `file_type=5` 的文件通过 `sort_id`（0/1/2）区分语言
- 查询游乐详情（`buildAmusementProgramResponse`）时，`file_type=5` 的文件按 `sort_id` 分别归入三个 Map 返回

### 修改文件汇总

| 文件 | 修改内容 |
|------|---------|
| `AmusementProgramOpReqVO.java` | 新增三个简介文件字段 |
| `AmusementProgramOpRespVO.java` | 新增三个简介文件字段 |
| `AmusementProgramServiceImpl.java` | `saveFileInfo`/`updateFileInfo` 扩展参数；查询详情时处理 `file_type=5` |
| `AmusementProgramFileInfo.java` | 更新 `file_type` 注释（新增 5-简介文件） |
| `AmusementRidesServiceImpl.java` | App 端详情返回 `introductionList`（三语简介）与 `explanationScriptFileUrl` |
| `AmusementRidesDetailRespVO.java` | 新增 `introductionList`、`explanationScriptFileUrl` 字段 |

### Word 文档内容 Redis 缓存（WordContentCacheDAO）

App 端游乐详情接口解析简介文档（HTTP 下载 Word + POI 解析，单个文档最坏 15s）时，通过 Redis 缓存解析结果，实现参照 `PointSearchCacheDAO`：

- **缓存 Key**：`h5_word_content:{urlMd5}`（文档下载链接的 MD5，按 URL 粒度）
- **缓存值**：解析后的纯文本内容 JSON；空值占位符 `NULL_PLACEHOLDER` 防穿透
- **过期时间**：随机 50-70 分钟（防雪崩，`H5CacheUtils.calculateWordExpire()`）；空值占位 5 分钟
- **防击穿**：按 URL 粒度 Redisson 分布式锁 `lock:h5:word_content:{urlMd5}`，未抢到锁返回空内容（不抛 500，与解析失败兜底行为一致）
- **降级**：Redis/Redisson 异常时直接回源下载解析，不阻断接口
- 回源失败（下载超时、格式非 .doc/.docx）：返回 `""` 并写短过期空值占位，5 分钟内不重试

**注意**：B 端更新游乐项目重新上传简介文件会生成新 URL，旧缓存随过期自然淘汰，无需主动失效；`WordContentCacheDAO.evict(wordUrl)` 保留手动清理入口。

---

## V12 演出节目时间字段与 H5 距离计算

### 数据库变更

**迁移脚本**：`V12__add_performance_time.sql`

| 表名 | 字段 | 类型 | 说明 |
|------|------|------|------|
| `performance_program_basic_info` | `performance_time` | VARCHAR(200) | 演出时间（字符串，200字内） |

### 代码变更

#### VO 层

`PerformanceProgramBasicInfo`、`PerformanceProgramOpReqVO`、`PerformanceProgramOpRespVO`、`WindowTheWorldDataRespVO` 新增 `performanceTime` 字段。

#### H5 演出列表距离/步行时间计算

`WindowTheWorldDataServiceImpl.getWindowTheWorldData` 方法中，在从坐标配置表获取经纬度后，新增距离和步行时间计算（3处）：

```java
if (reqVO.getLat() != null && reqVO.getLng() != null) {
    double dist = calculateDistanceWithBaidu(reqVO.getLat(), reqVO.getLng(),
        coord.getLatitude().doubleValue(), coord.getLongitude().doubleValue());
    double distKm = dist / 1000;
    windowTheWorldDataRespVO.setDistance(String.format("%.2f", distKm) + "km");
    double walkMinutes = distKm / 0.084;
    if (walkMinutes < 1) walkMinutes = 1;
    windowTheWorldDataRespVO.setWalkTime(String.format("%.0f", walkMinutes) + "分钟");
}
```

> 步行速度按 0.084 km/min（约 5.04 km/h）计算，最少 1 分钟。

### 修改文件汇总

| 文件 | 修改内容 |
|------|---------|
| `V12__add_performance_time.sql` | 新增 `performance_time` 字段 |
| `PerformanceProgramBasicInfo.java` | 新增 `performanceTime` 字段（`@TableField(updateStrategy = FieldStrategy.ALWAYS)`） |
| `PerformanceProgramOpReqVO.java` | 新增 `performanceTime` |
| `PerformanceProgramOpRespVO.java` | 新增 `performanceTime` |
| `WindowTheWorldDataRespVO.java` | 新增 `performanceTime` |
| `PerformanceProgramServiceImpl.java` | 新增/更新时处理 `performanceTime` |
| `WindowTheWorldDataServiceImpl.java` | 3处新增 distance/walkTime 计算 |

---

## 沙坡头演出节目距离排序

### 背景

沙坡头景区（tenant_id=130）没有演出节目排班数据（`performance_schedule` 表为空），原有演出列表逻辑依赖排班数据构建 `TimeData`，导致沙坡头演出列表无法正常返回数据。

### 解决方案

新增 `buildShapotouWindowTheWorldData` 方法（154行），在 `getWindowTheWorldData` 入口处判断 `tenantId=130` 时直接走此方法，跳过排班/时间表逻辑。

### 核心逻辑

| 步骤 | 说明 |
|------|------|
| 1. 判断租户 | `"130".equals(tenantId)` 时走沙坡头专用逻辑 |
| 2. 保留节目自身坐标 | 沙坡头保持 GCJ-02，不从坐标配置表覆盖 |
| 3. 查询主图 | `performance_program_file_info`（fileType=1, sortId=0） |
| 4. 查询演出地点 | 按 `performanceLocationIds` 从坐标配置表查询地点名称和坐标 |
| 5. 距离计算 | 用坐标配置表坐标（沙坡头为 GCJ-02）计算距离 |
| 6. 排序 | sortType=1（推荐排序，按 performanceId）；sortType=2（离我最近，按距离） |

### 排序效果

| sortType | 排序依据 |
|----------|---------|
| 1（推荐排序） | 按 `performanceId` 正序 |
| 2（离我最近） | 按距离正序（距离 null 排最后） |

### 修改文件

| 文件 | 修改内容 |
|------|---------|
| `WindowTheWorldDataServiceImpl.java` | L163-170 新增沙坡头分支判断；L446-580 新增 `buildShapotouWindowTheWorldData` 方法 |

---

## 境外坐标处理（ChinaBoundary）

### 概述

新增 `ChinaBoundary.java` 工具类，使用简化中国陆地边界多边形 + PNPOLY 射线法判断坐标是否在中国境内。替代旧的粗略矩形 `outOfChina` 检查，精确处理德天（中越边境）跨境坐标。

### ChinaBoundary.java

**位置**：`yudao-module-system/.../util/geocode/ChinaBoundary.java`

#### 核心设计

| 组件 | 说明 |
|------|------|
| 边界多边形 | ~40 个顶点的简化中国陆地边界 `CHINA_BOUNDARY` 数组 |
| 中越边境 | 在德天附近精确描绘，顶点 `[106.73, 22.85]` |
| PNPOLY 算法 | 射线交叉法判断点是否在多边形内部 |
| `contains(lng, lat)` | 判断坐标是否在中国境内 |
| `outOfChina(lng, lat)` | `!contains(lng, lat)` |

#### 已知限制

- 北部边界简化为直线，蒙古/中亚边境附近可能误判
- 适合景区级应用（德天坐标 106.72-106.73°E, 22.84-22.86°N），不适合全国精确判定

### CoordinateTransformUtils.java 改造

`outOfChina` 方法改为委托 `ChinaBoundary.outOfChina()`：

```java
public static boolean outOfChina(double lng, double lat) {
    return ChinaBoundary.outOfChina(lng, lat);
}
```

> 旧的矩形常量仍在源码中（L37-44），但不再使用。

### GeocodeUtils.java 改造

`getAddressByCoordinate` 方法新增境外检查（L78-82）：

```java
if (ChinaBoundary.outOfChina(longitude, latitude)) {
    log.info("[getAddressByCoordinate] 坐标在中国境外, lng={}, lat={}, 跳过高德API", longitude, latitude);
    return null;
}
```

| 行为 | 说明 |
|------|------|
| 境外坐标 | 返回 `null`，不调高德 API，不缓存 |
| 境内坐标 | 正常调高德 API 获取 address |

**注意**：调用方需处理 `null` 返回值。

### 修改文件汇总

| 文件 | 修改内容 |
|------|---------|
| `ChinaBoundary.java` | **新建**：中国边界多边形 + PNPOLY 射线法 |
| `CoordinateTransformUtils.java` | `outOfChina` 委托 `ChinaBoundary.outOfChina()` |
| `GeocodeUtils.java` | L78-82 新增境外检查，境外返回 null |

### 前端同步

需与前端同步实现相同的中国边界判断：
- `scenic_pilot_admin_web/src/utils/chinaBoundary.ts`
- `scenic_pilot_h5/src/utils/chinaBoundary.ts`

---

## ScenicTenantConstants 扩展与 keepGcj02 重构

### 概述

将原先散布在三个 H5 服务中的硬编码租户 ID 判断（`"130"`、`"131"`、`"128"`）集中到 `ScenicTenantConstants` 常量类，同时**移除 131（德天）的 GCJ-02 直通**，因为德天 H5 使用 Leaflet（WGS-84），应走坐标转换。

### ScenicTenantConstants 扩展

**位置**：`yudao-module-system/.../enums/common/ScenicTenantConstants.java`

| 新增内容 | 说明 |
|---------|------|
| `DETIAN_TENANT_ID = 131L` | 德天瀑布景区租户 ID |
| `GCJ02_PASSTHROUGH = Set.of(130L)` | 全模块 GCJ-02 直通集合（仅沙坡头） |
| `SHOPPING_GCJ02_PASSTHROUGH = Set.of(130L, 128L)` | 服务设施模块 GCJ-02 直通集合（沙坡头+大理） |
| `isGcj02Passthrough(Long/String)` | 判断全模块是否 GCJ-02 直通 |
| `isShoppingGcj02Passthrough(Long/String)` | 判断服务设施模块是否 GCJ-02 直通 |

### 行为变化

| 服务 | 改造前 | 改造后 |
|------|--------|--------|
| AmusementRidesServiceImpl | `"131"\|\| "130"` → keepGcj02=true | `isGcj02Passthrough()` → 131=false, 130=true |
| ShoppingFacilAppServiceImpl | `"128"\|\| "131"\|\| "130"` → keepGcj02=true | `isShoppingGcj02Passthrough()` → 131=false, 128/130=true |
| WindowTheWorldDataServiceImpl | `"131"\|\| "130"` → keepGcj02=true | `isGcj02Passthrough()` → 131=false, 130=true |

**关键变化**：德天(131) 从 keepGcj02=true 变为 false，现在走 WGS-84 转换。这是正确的，因为德天 H5 使用 Leaflet（WGS-84），而非高德地图（GCJ-02）。

### calculateDistanceWithBaidu Javadoc

三个服务的 `calculateDistanceWithBaidu` 方法均新增 Javadoc，说明输入坐标系：
- 坐标配置表坐标为 WGS-84
- 沙坡头(130) keepGcj02 模式下为 GCJ-02，距离偏差可忽略

### 测试

`ScenicTenantConstantsTest.java`（117行）验证 `isGcj02Passthrough` 和 `isShoppingGcj02Passthrough` 的 Long/String 重载、null 安全、格式安全。

### 修改文件汇总

| 文件 | 修改内容 |
|------|---------|
| `ScenicTenantConstants.java` | 新增 DETIAN_TENANT_ID、两个 Set、四个方法 |
| `AmusementRidesServiceImpl.java` | 2处 keepGcj02 改用 `isGcj02Passthrough()` + Javadoc |
| `ShoppingFacilAppServiceImpl.java` | 2处 keepGcj02 改用 `isShoppingGcj02Passthrough()` + Javadoc |
| `WindowTheWorldDataServiceImpl.java` | 3处 keepGcj02 改用 `isGcj02Passthrough()` + Javadoc |
| `ScenicTenantConstantsTest.java` | **新建**：117行测试 |

---

## HandDrawnPath 模块（手绘地图路网导航）

### 概述

手绘地图路网导航模块，支持在景区手绘地图上构建节点-边路网图，通过 Dijkstra 最短路径算法为 H5 用户提供路径导航。

### 数据结构

**V13 迁移脚本**：`V13__hand_drawn_path_network.sql`

#### hand_drawn_path_node（节点表）

| 字段 | 类型 | 说明 |
|------|------|------|
| id | BIGSERIAL | 主键 |
| scenic_type | SMALLINT | 景区类型（1=世界之窗, 7=德天） |
| node_type | SMALLINT | 节点类型（1=POI节点, 2=路口/途经点） |
| poi_id | BIGINT | 关联 POI ID（scenic_spot_coordinate_info.id） |
| node_name | VARCHAR(100) | 节点名称 |
| longitude | NUMERIC(10,7) | 经度（WGS-84） |
| latitude | NUMERIC(10,7) | 纬度（WGS-84） |

#### hand_drawn_path_edge（边表）

| 字段 | 类型 | 说明 |
|------|------|------|
| id | BIGSERIAL | 主键 |
| scenic_type | SMALLINT | 景区类型 |
| from_node_id | BIGINT | 起始节点 ID |
| to_node_id | BIGINT | 结束节点 ID |
| bidirectional | BOOLEAN | 是否双向通行（默认 true） |
| distance | NUMERIC(10,2) | 边距离（米，自动计算） |
| edge_geometry | TEXT | 边中间点坐标 JSON `[[lat,lng],...]` |

### 接口

#### B端管理接口（HandDrawnPathController）

| 接口 | 方法 | 路径 | 说明 |
|------|------|------|------|
| 新增节点 | POST | `/admin-api/system/hand-draw-path/node/create` | 新增路网节点 |
| 编辑节点 | POST | `/admin-api/system/hand-draw-path/node/update` | 编辑路网节点 |
| 删除节点 | GET | `/admin-api/system/hand-draw-path/node/delete?id=` | 删除路网节点 |
| 节点列表 | GET | `/admin-api/system/hand-draw-path/node/list?scenicType=` | 获取路网节点列表 |
| 新增边 | POST | `/admin-api/system/hand-draw-path/edge/create` | 新增路网边 |
| 编辑边 | POST | `/admin-api/system/hand-draw-path/edge/update` | 编辑路网边 |
| 删除边 | GET | `/admin-api/system/hand-draw-path/edge/delete?id=` | 删除路网边 |
| 边列表 | GET | `/admin-api/system/hand-draw-path/edge/list?scenicType=` | 获取路网边列表 |
| POI列表 | GET | `/admin-api/system/hand-draw-path/pois?scenicType=` | 获取 POI 列表（供节点选择） |
| 地图配置 | GET | `/admin-api/system/hand-draw-path/map-config?scenicType=` | 获取手绘地图四角坐标+图片 |
| 批量导入POI节点 | POST | `/admin-api/system/hand-draw-path/node/batch-import-poi?scenicType=` | 从坐标配置表一键生成 POI 节点（幂等，跳过已有/占位坐标） |
| 自动连线 | POST | `/admin-api/system/hand-draw-path/edge/auto-connect?scenicType=&maxDistanceMeters=` | k-NN + 度数上限 + 桥接自动连线（幂等） |
| 边上插入路口 | POST | `/admin-api/system/hand-draw-path/node/insert-on-edge` | 在边点击位置插入路口节点并分割原边为两条新边 |
| 推荐阈值 | GET | `/admin-api/system/hand-draw-path/edge/auto-connect-threshold?scenicType=` | 基于最近邻距离分位数推荐连线阈值（中位数/P75） |

> **删除节点级联删边**：`deleteNode` 在同一事务内级联软删引用该节点的所有边（`EdgeMapper.selectAllByNodeId`），防止悬空边在 Dijkstra 寻路时形成 0 权捷径。前端确认框「将同时删除 N 条关联边」即对应此行为。

#### H5 导航接口（HandDrawnPathAppController）

| 接口 | 方法 | 路径 | 说明 |
|------|------|------|------|
| 路径导航 | POST | `/app-api/system/hand-draw-path/navigate` | Dijkstra 最短路径导航 |

**导航请求参数**（HandDrawnPathNavigateReqVO）：

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| scenicType | Integer | 是 | 景区类型 |
| fromPoiId | Long | 是 | 起点 POI ID（H5 以 0 表示"当前位置"，配合 userLat/userLng 吸附最近节点） |
| toPoiId | Long | 是 | 终点 POI ID |
| userLat | Double | 否 | 用户当前纬度 |
| userLng | Double | 否 | 用户当前经度 |

**导航响应**（HandDrawnPathNavRespVO）：

| 字段 | 类型 | 说明 |
|------|------|------|
| routeName | String | 路线名称（"起点 → 终点"） |
| startPointName | String | 起点名称 |
| endPointName | String | 终点名称 |
| totalDistance | BigDecimal | 总距离（米） |
| estimatedDuration | Integer | 预计时长（秒，按 1.4 m/s 步行速度） |
| points | List<NavPointVO> | 导航路径点列表 |

**NavPointVO**：

| 字段 | 类型 | 说明 |
|------|------|------|
| sortOrder | Integer | 排序序号 |
| pointType | Integer | 点类型（1=POI节点, 2=途经点） |
| lat | BigDecimal | 纬度（7位小数） |
| lng | BigDecimal | 经度（7位小数） |
| pointName | String | 点名称（途经点为 null） |

### Dijkstra 最短路径算法

#### 核心流程

```
1. 加载路网（节点 + 边）
2. POI ID → 路网节点（两层查找）
   ├── 第一层：直接按 poi_id 匹配
   └── 第二层：poiId 作为 relation_id → 坐标表 PK → 再匹配
3. 起点未找到且有用户坐标 → 找最近节点（30米阈值）
4. 构建邻接表（双向边自动反向）
5. Dijkstra 搜索（优先队列，距离单位厘米避免浮点精度）
6. 回溯路径节点序列
7. 构建导航 polyline（节点坐标 + 边中间点）
8. 计算总距离和时长
```

#### POI → 节点两层查找

调用 `ScenicSpotCoordinateControllerInfoMapper.selectByScenicTypeAndRelationId(scenicType, relationId)` 查询坐标配置表，不限 relationType（因 H5 传入的 endPointId 可能是任意类型）。

#### 最近节点吸附

当起点 POI 无对应节点且有用户坐标时，使用 Haversine 公式找最近的路网节点，**30米阈值**——超过则放弃吸附返回 null。

#### 边距离自动计算

创建/更新边时，若未传 `distance`，自动计算：
1. 取两端节点坐标 + 边中间点（edgeGeometry JSON）
2. 依次累加 Haversine 距离

### 自动连线算法（k-NN + 度数上限 + 桥接）

`autoConnectEdges` 为运营提供一键连线，流程：**过滤脏数据 → k-NN 候选 → 度数贪心 → 桥接连通分量 → 批量插入**。曾用 Delaunay 三角剖分（产出网格过密、节点度数高达 9、大量跨区域边），已废弃，JTS 依赖不再引用（pom 保留）。

#### 核心参数（HandDrawnPathServiceImpl 常量）

| 常量 | 值 | 说明 |
|------|-----|------|
| `KNN_K_POI` | 1 | POI 节点（node_type=1）近邻数：只挂载最近 1 个节点，像挂在骨架上 |
| `KNN_K_INTERSECTION` | 3 | 路口节点（node_type=2）近邻数：互相连接形成路网骨架 |
| `MAX_DEGREE` | 4 | 节点度数上限（含数据库已有边） |

#### 算法流程

```
1. 过滤占位坐标 (0,0) 节点（历史脏数据，WARN 提醒清理）
2. 构建已有边归一化键集合（min_max，双向边 A→B 与 B→A 同键）
3. 距离矩阵预计算一次（Haversine 对称矩阵，k-NN/度数贪心/桥接复用）
4. buildKnnPairs：每节点取最近 k 个"尚未连接"的邻居（排除已有边、距离=0、超距）
   - 对称模式：任一端选中对方即成候选（D50m-B15m-C10m-A5m 链中 D 选 B 即成边）
   - 最近邻已连边则顺延到下一个未连接的，不浪费名额
5. enforceMaxDegree：候选边按距离升序贪心，任一端度数（含所有 DB 已有边，
   与 Dijkstra 邻接口径一致）达到 MAX_DEGREE 则跳过
6. bridgeDisconnectedComponents：并查集找连通分量（只用两端点均有效的已有边，
   跳过连向 (0,0) 节点的边防止幽灵合并），每轮加 1 条全局最短跨分量边
   （带阈值截断的最小生成森林）；桥接不受度数上限限制（连通性优先），端点超限 WARN
7. 全局最短跨分量边 > maxDistanceMeters ⇒ 所有跨分量对均超距 ⇒ 停止桥接，
   剩余非主分量节点即"孤岛"（两点距离过长且中间无节点不自动连线，留运营手动处理）
```

#### 响应字段（HandDrawnPathAutoConnectRespVO）

| 字段 | 说明 |
|------|------|
| candidateCount | k-NN 候选边总数 |
| createdCount | 本次新增边数（k-NN 接受 + 桥接） |
| skippedCount | 被度数上限裁剪的候选边数 |
| bridgeCount | 桥接边数（跨分量最短边） |
| isolatedCount | 孤岛节点数 = 过滤后总节点数 − 最大连通分量节点数（无法导航到主路网） |

#### 推荐阈值（getAutoConnectThreshold）

基于全节点最近邻距离分布推荐 `maxDistanceMeters`：世界之窗推荐 60m（中位数 20.7m / P75 28.0m）、德天推荐 140m（中位数 33.9m / P75 94.0m）。同一阈值同时控制 k-NN 邻居选取和桥接上限。

#### 批量导入 POI 节点（batchImportPoiNodes）

拉取坐标配置表（`scenic_spot_coordinate_info`，全部 relation_type）生成 node_type=1 节点，`poiId` = 坐标表主键。幂等：已有相同 `poiId` 的节点自动跳过；占位坐标 (0,0) 跳过。世界之窗实测 194 条坐标 → 170 新增 / 24 跳过。

#### 边上插入路口（insertNodeOnEdge）

点击边任意位置（后端投影到边 polyline）创建 node_type=2 路口节点，原边删除并生成两条新边（距离守恒，中间点按分割点分配）。实测：38.66m 边分割为 19.33 + 19.33。

### 地图配置

| scenicType | 地图图片 | 四角坐标 |
|------------|---------|---------|
| 1（世界之窗） | `/static/images/map.jpg` | 左上[113.9616208, 22.5420192] → 右下[113.97412676, 22.5329384] |
| 7（德天） | `/static/images/map_dt.jpg` | 左上[106.7158091, 22.8615896] → 右下[106.7335548, 22.8513794] |

### 文件结构

```
controller/admin/handDrawnPath/
├── HandDrawnPathController.java          # B端管理
└── vo/
    ├── HandDrawnPathNodeSaveReqVO.java
    ├── HandDrawnPathNodeRespVO.java
    ├── HandDrawnPathEdgeSaveReqVO.java
    ├── HandDrawnPathEdgeRespVO.java
    ├── HandDrawnPathPoiVO.java
    ├── HandDrawnPathMapConfigRespVO.java
    ├── HandDrawnPathBatchImportRespVO.java
    ├── HandDrawnPathAutoConnectRespVO.java
    ├── HandDrawnPathInsertNodeReqVO.java
    └── HandDrawnPathThresholdRespVO.java

controller/app/handDrawnPath/
├── HandDrawnPathAppController.java       # H5 导航（41行）
└── vo/
    ├── HandDrawnPathNavigateReqVO.java
    └── HandDrawnPathNavRespVO.java

service/handDrawnPath/
├── HandDrawnPathService.java
└── impl/HandDrawnPathServiceImpl.java   # 核心实现（k-NN 自动连线 / Dijkstra 导航 / 边分割）

dal/dataobject/handDrawnPath/
├── HandDrawnPathNodeDO.java
└── HandDrawnPathEdgeDO.java

dal/mysql/handDrawnPath/
├── HandDrawnPathNodeMapper.java
└── HandDrawnPathEdgeMapper.java
```

### 错误码

| 错误码 | 说明 |
|--------|------|
| 1_002_036_000 | 路网节点不存在 |
| 1_002_036_001 | 路网边不存在 |

---

## Translate 模块（翻译代理）

### 概述

为 H5 端提供多语言翻译代理服务。采用 **千问 LLM 翻译** 策略，通过 Redis 缓存避免重复 API 调用；不再依赖百度翻译。

### 接口

| 项目 | 说明 |
|------|------|
| 路径 | `POST /app-api/system/translate` |
| Controller | `TranslateController.java`（38行） |
| 认证 | `@PermitAll` 免登录 |
| 租户 | `@TenantIgnore` 跳过租户隔离 |
| sit 放行 | `application-sit.yaml` permit-all-urls 已加 `/app-api/system/translate` |

### 请求/响应

**TranslateReqVO**：

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| from | String | 是 | 源语言代码（zh/en/vi...） |
| to | String | 是 | 目标语言代码 |
| queries | List<String> | 是 | 待翻译文本列表（批量） |

**TranslateRespVO**：

| 字段 | 类型 | 说明 |
|------|------|------|
| from | String | 源语言 |
| to | String | 目标语言 |
| results | List<String> | 翻译结果（与 queries 顺序一致） |

### 翻译策略

```
1. 查 Redis 缓存（key: translate:v2:{from}:{to}:{md5(query)}）
   ├── 命中 → 直接返回
   └── 未命中 → 收集到 missed 列表
2. 千问 LLM 翻译（若 AI 模块启用）
   ├── 成功 → 填入结果，缓存
   └── 失败 → 保留 null，最终返回原文
3. 兜底：翻译失败的项返回原文
```

### Redis 缓存

| 项目 | 说明 |
|------|------|
| Key 格式 | `translate:v2:{from}:{to}:{md5(query)}` |
| 过期时间 | 7 天 |
| 缓存时机 | 仅千问翻译成功时缓存 |

### 千问翻译 API

| 配置项 | 说明 |
|--------|------|
| `yudao.ai.qwen.enable` | 是否启用千问 |
| `yudao.ai.qwen.api-key` | 千问 API Key（`QWEN_API_KEY`） |
| `yudao.ai.qwen.base-url` | OpenAI 兼容端点；可带 `/v1`，初始化时会归一化 |
| `yudao.ai.qwen.model` | 模型，默认 `qwen3.7-flash` |
| 并发 | 单次批量翻译最多 4 个并发调用，并按文本去重 |

### 文件结构

```
controller/app/translate/
├── TranslateController.java             # 38行
└── vo/
    ├── TranslateReqVO.java
    └── TranslateRespVO.java

service/translate/
├── TranslateService.java
└── impl/TranslateServiceImpl.java       # 128行
```

### 配置

```yaml
yudao:
  ai:
    qwen:
      enable: true
      api-key: ${QWEN_API_KEY:}
      base-url: ${QWEN_BASE_URL:https://ws-mno34ngodebrem53.cn-beijing.maas.aliyuncs.com/compatible-mode/v1}
      model: ${QWEN_MODEL:qwen3.7-flash}
      temperature: 0.3
```

---

## LLM Translate SPI

### 概述

定义 LLM 翻译提供者接口（SPI），由 AI 模块实现，由 System 模块消费。实现解耦：System 模块不直接依赖 AI 模块，通过 `ObjectProvider<LlmTranslateProvider>` 注入，AI 模块禁用时不会导致启动失败。

### 接口定义

**位置**：`yudao-framework/yudao-common/src/main/java/cn/iocoder/yudao/framework/common/biz/ai/LlmTranslateProvider.java`

```java
public interface LlmTranslateProvider {
    List<String> translate(String from, String to, List<String> queries);
}
```

### 实现

**位置**：`yudao-module-ai/src/main/java/cn/iocoder/yudao/module/ai/service/translate/AiLlmTranslateProviderImpl.java`

| 项目 | 说明 |
|------|------|
| 激活条件 | `@ConditionalOnBean(name = "qwenChatModel")` — AI 模块启用且 Qwen 配置有效时 |
| 底层调用 | Spring AI `OpenAiChatModel`（Qwen OpenAI 兼容端点） |
| System Prompt | "你是一个专业翻译助手。请将用户输入的{from}文本翻译为{to}。只返回翻译结果..." |
| 语言映射 | 语言代码 → 语言名称（zh→中文, en→英语, vi→越南语, ja→日语...） |
| 失败处理 | 单条翻译失败返回 null，由 `TranslateServiceImpl` 返回原文 |

### 调用链

```
TranslateServiceImpl
  → ObjectProvider<LlmTranslateProvider>.getIfAvailable()
    → AiLlmTranslateProviderImpl.translate()
      → qwenChatModel.call(Prompt)
        → 阿里云百炼 MaaS OpenAI 兼容端点
```

---

## AI 模块启用与 Qwen 集成

### 概述

`yudao-module-ai` 模块从注释状态改为启用，并新增通义千问（Qwen）大模型集成，通过阿里云百炼 MaaS 的 OpenAI 兼容端点提供 LLM 能力。

### pom.xml 变更

| 文件 | 变更 |
|------|------|
| `pom.xml`（根） | `<!-- <module>yudao-module-ai</module> -->` → `<module>yudao-module-ai</module>` |
| `yudao-server/pom.xml` | AI 模块依赖取消注释 |

### AI 模块 DO/Mapper 包路径重构

为兼容项目框架，6 个 DO 和 5 个 Mapper 的 import 路径调整：

| 旧路径 | 新路径 |
|--------|--------|
| `framework.mybatis.core.dataobject.BaseDO` | `framework.mybatis.dataobject.BaseDO` |
| `framework.mybatis.core.mapper.BaseMapperX` | `framework.mybatis.mapper.BaseMapperX` |
| `framework.mybatis.core.query.LambdaQueryWrapperX` | `framework.mybatis.query.LambdaQueryWrapperX` |

**影响 DO**：AiMindMapDO, AiModelDO, AiToolDO, AiMusicDO, AiWorkflowDO, AiWriteDO

**影响 Mapper**：AiMindMapMapper, AiToolMapper, AiMusicMapper, AiWorkflowMapper, AiWriteMapper

### YudaoAiProperties.Qwen 配置

**位置**：`yudao-module-ai/.../framework/ai/config/YudaoAiProperties.java`

```java
@Data
public static class Qwen {
    private boolean enable;
    private String apiKey;
    private String baseUrl;
    private String model;
    private Double temperature;
    private Integer maxTokens;
}
```

### application.yaml 配置

```yaml
yudao:
  ai:
    qwen:
      enable: true
      api-key: ${QWEN_API_KEY:}
      base-url: ${QWEN_BASE_URL:https://ws-mno34ngodebrem53.cn-beijing.maas.aliyuncs.com/compatible-mode/v1}
      model: ${QWEN_MODEL:qwen3.7-flash}
      temperature: 0.3
```

### qwenChatModel Bean

**位置**：`AiAutoConfiguration.java` L257-278

```java
@Bean
@ConditionalOnProperty(value = "yudao.ai.qwen.enable", havingValue = "true")
public OpenAiChatModel qwenChatModel(YudaoAiProperties yudaoAiProperties) {
    // 使用 Spring AI OpenAiChatModel + OpenAiApi
    // baseUrl = 阿里云百炼 MaaS OpenAI 兼容端点
    // model = qwen3.7-flash
}
```

### V14 AI 模块表迁移

**迁移脚本**：`V14__ai_module_tables.sql`（490行）

创建 14 张 AI 模块表 + 12 个序列：

| 表名 | 说明 |
|------|------|
| `ai_api_key` | AI API 秘钥表 |
| `ai_model` | AI 模型表 |
| `ai_chat_role` | AI 聊天角色表 |
| `ai_chat_conversation` | AI Chat 对话表 |
| `ai_chat_message` | AI Chat 消息表 |
| `ai_tool` | AI 工具表 |
| `ai_mind_map` | AI 思维导图表 |
| `ai_write` | AI 写作表 |
| `ai_music` | AI 音乐表 |
| `ai_image` | AI 绘画表 |
| `ai_workflow` | AI 工作流表 |
| `ai_knowledge` | AI 知识库表 |
| `ai_knowledge_document` | AI 知识库-文档表 |
| `ai_knowledge_segment` | AI 知识库-文档分段表 |

> **注意**：AI 模块表继承 BaseDO（非 TenantBaseDO），不含 `tenant_id` 字段。

---

## ScenicSpotCoordinateControllerInfoMapper 新方法

### 新增方法

```java
default List<ScenicSpotCoordinateControllerInfo> selectByScenicTypeAndRelationId(
        Integer scenicType, Integer relationId) {
    return selectList(new LambdaQueryWrapperX<ScenicSpotCoordinateControllerInfo>()
            .eq(ScenicSpotCoordinateControllerInfo::getScenicType, scenicType)
            .eq(ScenicSpotCoordinateControllerInfo::getRelationId, relationId)
            .eq(ScenicSpotCoordinateControllerInfo::getDeleted, 0));
}
```

### 用途

供 `HandDrawnPathServiceImpl.findNodeByPoiId` 第二层查找使用：将 H5 传入的 `poiId` 作为 `relation_id` 查询坐标配置表，不限 `relationType`（因 endPointId 可能是任意业务类型）。

---

## 腾讯文档 Token 自动管理（企业账号 / 应用级账号）

### 概述

腾讯文档 API 的 access_token 是 JWT。采用**企业账号（应用级账号）+ OAuth 2.0 自动获取和刷新**策略，无需用户手动授权，access_token 过期时自动用 refresh_token 刷新，refresh_token 过期（1年）时管理员通过 API 重新获取。

### OAuth 2.0 接口（腾讯文档官方）

| 接口 | URL | 方法 | 用途 |
|------|-----|------|------|
| 应用级账号 Token | `https://docs.qq.com/oauth/v2/app-account-token` | GET | 首次获取 Token（需 client_id + client_secret） |
| 刷新 Token | `https://docs.qq.com/oauth/v2/token` | GET | access_token 过期时刷新（需 refresh_token） |

### Token 有效期

| Token | 有效期 | Redis Key | 说明 |
|-------|--------|-----------|------|
| access_token | 3 天（259200 秒） | `tencent_docs:access_token` | API 调用凭证，过期自动刷新 |
| refresh_token | 1 年 | `tencent_docs:refresh_token` | 刷新 access_token，过期需重新调 app-account-token |
| open_id | 永久（不变） | `tencent_docs:open_id` | 用户唯一标识，从 app-account-token 响应的 user_id 获取 |

### 自动化流程

```
应用启动
  → init(): Redis 无 access_token?
    → fetchAppAccountToken(): GET /oauth/v2/app-account-token
      → 存 access_token + refresh_token + open_id 到 Redis

API 调用时
  → getToken(): access_token 过期?
    → refreshToken(): GET /oauth/v2/token?grant_type=refresh_token
      → 更新 access_token 到 Redis
    → 返回新 access_token

1年后 refresh_token 过期
  → 管理员调 POST /admin-api/system/tencent-docs/token/init
    → 重新 fetchAppAccountToken()
```

### 配置

```yaml
yudao:
  tencent-docs:
    # 个人账号（已注释，保留作为 fallback）
    # client-id: bd5259a5283c4e4a96592ccc4b8b6f33
    # access-token: eyJ...
    # open-id: 7e5ce18043c34fbd9fc54d4daf0e634a

    # 企业账号（应用级账号）
    client-id: 169d708a0f614aa49e330ee2ce7781aa
    client-secret: m5wrozsCpcnmgszsBl4tAsJ3W4fB7RYf
    # access-token / open-id 通过 app-account-token 自动获取
    oauth:
      app-account-token-url: https://docs.qq.com/oauth/v2/app-account-token
      token-url: https://docs.qq.com/oauth/v2/token
    enabled: true
```

### 设计策略

| 项目 | 说明 |
|------|------|
| 存储 | Redis 3 个 Key（access_token + refresh_token + open_id）；yaml 兜底 |
| 启动初始化 | Redis 无 access_token 时自动调 app-account-token 获取 |
| 读取 | `getToken()` 读 Redis → 过期自动调 `refreshToken()` → 返回新 token |
| open_id | 从 app-account-token 响应的 `user_id` 自动获取，不再 yaml 硬编码 |
| JWT exp 解码 | 使用 hutool `JWT.of(token).getPayload("exp")`，Unix 秒时间戳 |
| 自动刷新 | access_token 过期 → refreshToken()；refresh_token 过期 → fallback app-account-token |
| 自动告警 | Quartz 任务 `TencentDocsTokenMonitorJob` 每天 9:00 检查 |

### 文件结构

```
util/tencentdocs/
├── TencentDocsUtils.java             # API 调用（open-id 来源改为 tokenManager.getOpenId()）
└── TencentDocsTokenManager.java       # Redis 存储 + OAuth 自动获取/刷新

controller/admin/tencentdocs/
├── TencentDocsTokenController.java    # 管理：/token/init + /token + /token-status
└── vo/
    └── TencentDocsTokenUpdateReqVO.java

job/
└── TencentDocsTokenMonitorJob.java    # Quartz 监控任务

dal/redis/
└── RedisKeyConstants.java             # TENCENT_DOCS_ACCESS_TOKEN + REFRESH_TOKEN + OPEN_ID
```

### TencentDocsTokenManager

**位置**：`util/tencentdocs/TencentDocsTokenManager.java`

| 方法 | 说明 |
|------|------|
| `getToken()` | 读取 Redis access_token → 过期则自动调 `refreshToken()` → 返回 |
| `getOpenId()` | 读取 Redis open_id（从 app-account-token 响应获取） |
| `fetchAppAccountToken()` | GET /oauth/v2/app-account-token → 存 access_token + refresh_token + open_id |
| `refreshToken(refreshToken)` | GET /oauth/v2/token?grant_type=refresh_token → 更新 access_token |
| `updateToken(newToken)` | 手动更新 access_token（fallback） |
| `isExpired()` | 解码 JWT exp 检查过期 |
| `getDaysRemaining()` | 剩余天数 |
| `getExpiryTime()` | JWT exp → Date |
| `getTokenStatus()` | Map：hasAccessToken/hasRefreshToken/openId/isExpired/daysRemaining/autoRefreshEnabled |
| `init()` (PostConstruct) | 启动时 Redis 无 token 则自动调 fetchAppAccountToken() |

### 管理接口

| 接口 | 方法 | 路径 | 说明 |
|------|------|------|------|
| 获取应用级 Token | POST | `/admin-api/system/tencent-docs/token/init` | 强制调 app-account-token，获取全新 access_token + refresh_token + open_id |
| 手动更新 token | POST | `/admin-api/system/tencent-docs/token` | fallback：body `{accessToken}`，手动写入 Redis |
| 查询状态 | GET | `/admin-api/system/tencent-docs/token-status` | 返回 access_token/refresh_token/open_id 状态 + 自动刷新状态 |

### TencentDocsUtils 改造

| 改造点 | 说明 |
|--------|------|
| `buildAuthHeaders()` | `open-id` 来源改为 `tokenManager.getOpenId()`（Redis 优先，yaml 兜底） |
| `client-id` | 继续从 yaml 读取（企业 client_id） |
| `sendHttpRequest()` | 检测响应 `code:400006`（认证失败），ERROR 日志 |

### 应用级账号特点

| 特点 | 说明 |
|------|------|
| 无需用户手动授权 | 定时任务场景完美匹配，无需 callback URL |
| 自动获取 Open ID | 响应包含 `user_id`（即 Open ID），不再需要 yaml 硬编码 |
| 文档需共享给应用账号 | 应用级账号是独立账号，需在腾讯文档中将文档共享给它（只读权限即可） |
| 1GB 存储空间 | 足够使用（只读+少量 Excel 上传） |
| 不支持游客访问该账号文档 | 不影响（只读取共享给它的文档） |

### TencentDocsTokenMonitorJob

| 项目 | 说明 |
|------|------|
| Bean 名称 | `tencentDocsTokenMonitorJob` |
| Cron | `0 0 9 * * ?`（每天 9:00） |
| 剩余 ≤5 天 | WARN 日志 |
| 已过期/无 token | ERROR 日志，提示调用 `POST /admin-api/system/tencent-docs/token/init` |
| 正常 | INFO 日志 |

### 验证步骤

| 步骤 | 操作 | 验证点 |
|------|------|--------|
| 1 | 启动应用 | `init()` 自动调 app-account-token，Redis 存入 token |
| 2 | `GET /admin-api/system/tencent-docs/token-status` | 确认 access_token + refresh_token + open_id 都已存储 |
| 3 | 调用腾讯文档 API | 验证 API 调用成功（文档权限正常） |
| 4 | Redis 删除 access_token（保留 refresh_token） | 验证自动刷新 |
| 5 | 再次触发同步 | 日志显示自动刷新成功 |

### TencentDocsTokenMonitorJob

| 项目 | 说明 |
|------|------|
| Bean 名称 | `tencentDocsTokenMonitorJob` |
| Cron | `0 0 9 * * ?`（每天 9:00） |
| 剩余 ≤5 天 | WARN 日志 |
| 已过期/无 token | ERROR 日志，提示调用 `POST /admin-api/system/tencent-docs/token` |
| 正常 | INFO 日志 |
| Quartz 注册 | 需在 `infra_job` 表手动注册（见下方 SQL） |

### Quartz 注册

通过 Flyway 脚本 `V15__register_quartz_jobs.sql` 自动注册：

```sql
INSERT INTO public.infra_job (id, "name", status, handler_name, handler_param, cron_expression, ...)
VALUES(38, '腾讯文档Token监控', 1, 'tencentDocsTokenMonitorJob', '', '0 0 9 * * ?', ...)
ON CONFLICT (id) DO NOTHING;
```

`status=1`（NORMAL），应用启动时 Quartz 自动注册调度。

### 注意事项

- 本地开发环境 `application-local.yaml` 已注释掉 `QuartzAutoConfiguration` 排除配置（临时启用），本地 Quartz 现已启用。如需禁用 Quartz，取消注释该行即可
- 腾讯文档控制台获取新 token 后，管理员调用 `POST /admin-api/system/tencent-docs/token` 更新即可，无需改 yaml 重启
- **重启后 token 回退**：应用重启时 `TencentDocsTokenManager.init()` 从 yaml 初始化 token 到 Redis，若 yaml 中的 token 已过期，Redis 中的新 token 会被旧 token 覆盖。需在重启后重新调用 API 更新
- yaml 中的 `access-token` 仍作为 Redis 初始化值和兜底，建议定期同步
- API 范围限制约 10000 单元格不变，详见"腾讯文档同步接口"章节

---

## 测试文件清单

| 测试文件 | 行数 | 说明 |
|---------|------|------|
| `ChinaBoundaryTest.java` | 109 | 中国边界多边形 PNPOLY 测试（境内/境外/边境点） |
| `CoordinateTransformUtilsTest.java` | 101 | 坐标转换测试（GCJ-02↔WGS-84、outOfChina 委托） |
| `GeocodeUtilsTest.java` | 21 | 高德逆地理编码测试（境外返回 null） |
| `ScenicTenantConstantsTest.java` | 117 | 租户常量测试（Long/String 重载、null 安全） |

**位置**：`yudao-module-system/src/test/java/cn/iocoder/yudao/module/system/`

---

## 游乐项目腾讯文档同步 Job（amusementProgramSyncJob）

### 概述

从腾讯文档在线表格定时同步游乐项目的开放时间、等待时间、运营状态。Quartz 定时任务，按 `amusement_name` 匹配 `tenant_id=125`（世界之窗）的游乐项目，更新 `amusement_program_basic_info` 和 `amusement_program_detail_info` 表。每次同步后生成 Excel 结果明细并上传 OSS。

### 配置

```yaml
yudao:
  tencent-docs:
    amusement-file-id: DTmF6VXVUZEtJaWpa  # 游乐项目专用文档ID（独立于演出时间表文档）
    amusement-sheet-id: BB08J2  # 游乐项目 sheet ID
```

| 环境 | amusement-file-id | amusement-sheet-id |
|------|-------------------|-------------------|
| local | `DTmF6VXVUZEtJaWpa` | `BB08J2` |
| sit | `DTmF6VXVUZEtJaWpa` | `BB08J2` |
| prod | `DTHZwTUttbU5OcktJ` | `BB08J2` |

> 游乐项目同步已与演出时间同步的 `file-id` 解耦，改用独立文档 `amusement-file-id`（2026-09-10）。

### Sheet 列结构（6列）

| 列索引 | 列名 | 数据类型 | DB表 | DB字段 |
|--------|------|---------|------|--------|
| col0 | 项目名称 | text | - | `amusement_name`（匹配键，不更新） |
| col1 | 运营时间 | text | - | 忽略 |
| col2 | 开放起始时间 | time | detail | `opening_start_time`（"HH:mm"） |
| col3 | 开放结束时间 | time | detail | `opening_end_time`（"HH:mm"） |
| col4 | 等待时间 | number | detail | `waiting_time`（Integer，"-"→null，无法解析时抛异常） |
| col5 | 运营状态 | text | basic | `operational_status`（"运营中"→true，"暂停运营"→false） |

### Quartz 配置

| 项目 | 值 |
|------|-----|
| Bean 名称 | `amusementProgramSyncJob` |
| Cron | `0 30/15 8-22 * * ?`（8:30-22:45 每15分钟） |
| 时间守卫 | 代码检查 `LocalTime.now() > 22:00` 跳过（双重保险） |
| 租户 | `@TenantIgnore` + 手动 `eq(tenantId, 125L)` |

### 同步逻辑

```
1. 时间守卫: >22:00 → skip
2. fetchSheetData(fileId, amusementSheetId, "A1:F50")
3. 解析 gridData.rows（跳过行0=表头）:
   - col0 → amusementName（匹配键）
   - col2 → time → "HH:mm" → openingStartTime
   - col3 → time → "HH:mm" → openingEndTime
   - col4 → number→Integer / "-"→null / 无法解析→抛IllegalArgumentException
   - col5 → "运营中"→true / "暂停运营"→false → operationalStatus
4. 空行检测: amusementName 和 statusText 均为 null → break（结束循环，不再处理后续行）
5. 逐行格式校验（任一失败 → 跳过整行，记录 failReason）
6. 按 amusementName + tenantId=125 查 basic 表
7. 匹配成功:
   - 更新 basic: operationalStatus（校验通过后必定写入，已通过白名单校验保证非 null）
   - 更新 detail: openingStartTime, openingEndTime, waitingTime（仅非 null 字段写入，null 跳过保留原值）
8. 收集每行同步结果到 List<AmusementSyncItemResult>
9. 生成 Excel 结果明细（POI XSSFWorkbook，7列，waitingTime 为 null 时留空非0）→ 上传 OSS（configKey=jobUploadFile，文件名保留原始名称）
10. 日志输出 ossUrl
11. 返回 TencentDocsSyncRespVO（totalCount, successCount, failCount, ossUrl, message，message 包含 ossUrl）
```

### 格式校验规则（8 条，短路式校验）

任一校验失败 → 整行跳过，不更新 DB，`result="校验失败"`，`failReason` 记录具体原因。

| # | 字段 | 校验规则 | 失败 failReason |
|---|------|---------|----------------|
| 1 | amusementName | 不可为空 | `"游乐项目名称为空，请检查腾讯文档"` |
| 2 | amusementName | length ≤ 1000 | `"游乐项目名称超过1000字符限制(当前{n}字符)"` |
| 3 | openingStartTime | 非 null 时匹配 `^([01][0-9]\|2[0-3]):[0-5][0-9]$` | `"开放起始时间格式错误: {值}，应为HH:mm格式(如09:00)"` |
| 4 | openingEndTime | 非 null 时匹配同上 | `"开放结束时间格式错误: {值}，应为HH:mm格式(如18:00)"` |
| 5 | start vs end | 都非 null 时 start < end | `"开放时间逻辑错误: 起始时间({s})不应晚于或等于结束时间({e})"` |
| 6 | waitingTime | 非 null 时 0 ≤ value ≤ 9999 | `"等待时间超出有效范围(0-9999分钟): 当前{值}"` |
| 7 | operationalStatus | 不可为空（null 或 `"-"` 均视为空） | `"运营状态为空，请检查腾讯文档"` |
| 8 | operationalStatus | 白名单：`"运营中"`/`"暂停运营"` | `"未知的运营状态: {值}，仅支持\"运营中\"或\"暂停运营\""` |

### `"-"` 的处理规则

| 字段 | `"-"` 处理 | 校验 | DB 动作 |
|------|---------|------|---------|
| openingStartTime | `"-"` → null | 跳过校验 | 不更新该字段，DB 保留原值 |
| openingEndTime | 同上 | 跳过校验 | 同上 |
| waitingTime | `"-"` → null | 跳过校验 | 不更新该字段，DB 保留原值 |
| waitingTime | 无法解析的文本（如"十5分钟"） | - | 抛 IllegalArgumentException，整行标记"失败" |
| operationalStatus | `"-"` → 视为空 | 触发 Rule 7 | 校验失败，整行跳过 |

### 结果状态

| result | failReason | 触发条件 |
|--------|-----------|---------|
| `"成功"` | 空 | 全部校验通过 + DB 更新成功 |
| `"校验失败"` | 具体校验原因 | 任一校验规则不满足，整行跳过 |
| `"未匹配"` | `"数据库中不存在该游乐项目，请检查项目名称是否一致"` | DB 匹配失败 |
| `"失败"` | 异常消息（如 `"等待时间无法解析为数字: 十5分钟，请填写纯数字(如15)"`） | 更新抛异常（含 getCellNumber 解析失败） |

### DB 更新规则

| 表 | 字段 | 更新条件 |
|----|------|---------|
| basic | operational_status | 校验通过后必定写入（已通过白名单校验，非 null） |
| detail | opening_start_time | 仅 non-null 时写入（`"-"` → null → 跳过，保留 DB 原值） |
| detail | opening_end_time | 同上 |
| detail | waiting_time | 同上 |

### 设计决策

| 决策 | 方案 | 理由 |
|------|------|------|
| 租户处理 | 手动 `eq(tenantId, 125L)` | DO 有 `@TenantIgnore`，拦截器不自动注入 |
| 事务 | 不使用 `@Transactional` | 每行更新独立，单行失败不影响其他行 |
| Excel | 每次同步生成结果明细 Excel 上传 OSS | 便于查看每条同步明细（成功/未匹配/失败） |
| OSS 路径 | 字典 `oss_upload_file_config` key=`jobUploadFile` → `guided-excursion/jobUploadFile/` | 自定义路径，不走 default |
| OSS 文件名 | `uploadFile(MultipartFile, configKey)` 使用 `originalFilename`（非 UUID） | 保留 `游乐项目同步结果_yyyyMMddHHmmss.xlsx` 可读名称 |
| OSS 清理 | `OssFileCleanupJob` 每天 3:00 清理 3 天前文件 | 防止文件堆积 |
| API接口 | 已补手动端点 `POST /admin-api/system/amusementProgram/syncFromTencentDocs`（限 tenantId=125，无 @PreAuthorize，与演出/观光车同步口径一致） | 原"仅 Quartz 定时触发"，后为 B 端手机页手动触发补充；failDetails 随响应返回 |
| Sheet ID | yaml `amusement-sheet-id` | 各环境统一 `BB08J2` |
| fileId | yaml `amusement-file-id`（独立于演出 `file-id`） | 游乐专用文档：local/sit=`DTmF6VXVUZEtJaWpa`、prod=`DTHZwTUttbU5OcktJ` |

### Quartz 注册

通过 Flyway 脚本 `V15__register_quartz_jobs.sql` 自动注册：

```sql
INSERT INTO public.infra_job (id, "name", status, handler_name, handler_param, cron_expression, ...)
VALUES(37, '游乐项目腾讯文档同步', 1, 'amusementProgramSyncJob', '', '0 30/15 8-22 * * ?', ...)
ON CONFLICT (id) DO NOTHING;
```

`status=1`（NORMAL），应用启动时 Quartz 自动注册调度。`ON CONFLICT DO NOTHING` 确保幂等。

### 文件结构

```
job/
└── AmusementProgramSyncJob.java        # Quartz Job（@TenantIgnore + 时间守卫）

service/amusementProgram/
├── AmusementProgramService.java        # 接口新增 syncFromTencentDocs()，返回 TencentDocsSyncRespVO
└── impl/
    └── AmusementProgramServiceImpl.java # 同步逻辑实现 + generateAndUploadResultExcel()

controller/admin/amusementProgram/vo/
└── AmusementSyncItemResult.java        # 行结果 VO（7字段）
```

### 注意事项

- 本地开发环境 `application-local.yaml` 已注释掉 `QuartzAutoConfiguration` 排除配置（临时启用），本地 Quartz 现已启用。如需禁用 Quartz，取消注释该行即可
- **首次执行验证结果**（2026-08-13）：总25行，成功15，未匹配10，失败0，耗时380ms。未匹配原因为 DB 中不存在对应游乐项目名称或名称不完全一致（如"寻梦环游" vs DB"追梦乐园"、"极速飞车" vs DB"极速卡丁车"等），属数据问题非代码 BUG
- 暂停运营的行（col5="暂停运营"）：col2/col3/col4 为文本"-"，解析为 null → 跳过更新，DB 保留原开放时间和等待时间
- `waitingTime`、`opening_start_time`、`opening_end_time` 为 null 时跳过更新（不写入 DB），DB 保留原值。仅非 null 字段才写入 UpdateWrapper
- 空行检测：amusementName 和 statusText 均为 null 时 break 退出循环，不再处理后续空行（避免空行误计为校验失败）
- `getCellNumber` 解析失败时抛 `IllegalArgumentException`（如文本"十5分钟"），异常被外层 catch 捕获，整行标记"失败"，waitingTime 字段为 null → Excel 显示空白
- Excel 结果中 waitingTime 为 null 时显示空白（非0），避免误导业务人员
- OSS 上传文件名保留原始名称（`游乐项目同步结果_yyyyMMddHHmmss.xlsx`），非 UUID 随机名
- 同步仅更新4个字段，不影响其他字段（如坐标、名称、介绍等）
- 新 Job 通过 Flyway V15 插入 `infra_job` 表后，需手动调用 `POST /admin-api/infra/job/sync` 注册到 Quartz `qrtz_*` 表才能被调度（详见 `## infra_job 定时任务运行机制` 章节）

---

## OSS 文件清理 Job（ossFileCleanupJob）

### 概述

定时清理 OSS 上 `guided-excursion/jobUploadFile/` 路径下超过 3 天的同步结果 Excel 文件，防止文件无限堆积。Quartz 定时任务，每天凌晨 3:00 执行。

### Quartz 配置

| 项目 | 值 |
|------|-----|
| Bean 名称 | `ossFileCleanupJob` |
| Cron | `0 0 3 * * ?`（每天凌晨 3:00） |
| 租户 | `@TenantIgnore` |
| 清理路径 | `guided-excursion/jobUploadFile/` |
| 保留天数 | 3 天 |

### 清理逻辑

```
1. ossClient.listObjects(bucket, prefix) 分页列举（每页1000）
2. 遍历每个 OSSObjectSummary:
   - lastModified < (now - 3天) → deleteObject
3. 单个删除失败 log.error 但不中断，继续删除其他文件
4. 返回删除数量
```

### OSSUtil 新增方法

| 方法 | 说明 |
|------|------|
| `deleteFilesByPrefixAndAge(String prefix, int daysToKeep)` | 按前缀列出文件，删除超过指定天数的，返回删除数量 |
| `uploadFile(MultipartFile file, String configKey)` | 重载方法，用指定字典 key 解析上传路径（不走 default） |
| `resolveUploadPathByConfigKey(String configKey)` | 按指定 configKey 查字典获取路径前缀 |

### Quartz 注册

通过 Flyway 脚本 `V17__register_oss_cleanup_job.sql` 自动注册：

```sql
INSERT INTO public.infra_job (id, "name", status, handler_name, handler_param, cron_expression, ...)
VALUES(39, 'OSS文件清理', 1, 'ossFileCleanupJob', '', '0 0 3 * * ?', ...)
ON CONFLICT (id) DO NOTHING;
```

`status=1`（NORMAL），需手动调用 `POST /admin-api/infra/job/sync` 注册到 Quartz `qrtz_*` 表。

### 文件结构

```
job/
└── OssFileCleanupJob.java              # Quartz Job（@TenantIgnore）

util/oss/
└── OSSUtil.java                         # 新增 deleteFilesByPrefixAndAge + uploadFile 重载
```

### 注意事项

- 清理路径覆盖演出时间同步与游乐项目同步的结果 Excel 上传路径（`guided-excursion/jobUploadFile/`）
- 保留 3 天（约 168 个文件），超期的自动删除
- 分页处理（每页 1000 个对象），支持大量文件清理
- 单个文件删除失败不中断，继续删除其他文件
- 新 Job 通过 Flyway V17 插入 `infra_job` 表后，需手动调用 `POST /admin-api/infra/job/sync` 注册到 Quartz `qrtz_*` 表才能被调度

---

## 演出时间表腾讯文档同步 Job（performanceScheduleSyncJob）

### 概述

从腾讯文档在线表格定时同步演出时间表数据（**每日覆盖模式**）。与游乐项目同步 Job 类似，但采用每日覆盖策略：每天只维护一条启用记录，15 分钟一次的同步覆盖该记录的详情，保证 H5 端演出数据准实时。

复用手动同步接口 `syncFromTencentDocs` 的五阶段流程（获取数据→预处理继承→批量匹配→DB写入→Excel+OSS），仅阶段4按 `dailyMode` 分支。手动同步接口保持旧行为（每次新建记录），仅 Job 走每日覆盖。

### Quartz 配置

| 项目 | 值 |
|------|-----|
| Bean 名称 | `performanceScheduleSyncJob` |
| infra_job id | 40 |
| Cron | `0 5/15 8-21 * * ?`（8:05-21:50 每15分钟，与游乐Job错开5分钟避免同时调腾讯文档API） |
| 时间守卫 | 代码检查 `LocalTime.now() > 22:00` 跳过（双重保险） |
| 租户 | `@TenantIgnore` + 手动 tenant 125（adminSJZC，user id=149） |
| Excel | 每次同步生成结果明细上传 OSS（`jobUploadFile` 字典 → `guided-excursion/jobUploadFile/`，文件名 `演出时间同步结果_<时间表名>_<ts>.xlsx`，清理Job 3天回收） |

### 每日覆盖逻辑（saveOrUpdateDailySyncResult）

`@Transactional` 事务方法，通过 self 调用（同 saveSyncResult 模式）。

**今日记录查询条件**（认领当日 isStart=1 的最新记录；手动同步 2026-09-07 起也走 daily 模式创建 isStart=1，job 认领并持续覆盖刷新属预期）：

```sql
is_start = 1 AND create_time = 今天 AND tenant_id = 125
AND scenic_type = 1 AND is_archive = 0 AND deleted = 0
ORDER BY id DESC LIMIT 1
```

| 路径 | 逻辑 |
|------|------|
| 命中（覆盖） | 更新主表（名称/时间范围/isStart=1）→ 逻辑删除该 scheduleId 全部旧 detail → insertBatch 新 detail |
| 未命中（新建） | insert 主表（isStart=1）→ insertBatch detail |

两条路径之后均执行：
- 回填节目 locationIds（覆盖式，同 saveSyncResult）
- **守卫式回写节目详情表时长**（`writeBackProgramDuration`，2026-09-16）：腾讯文档col2 → `performance_program_detail_info.performance_duration`，幂等（值相同不发UPDATE）；col2空保留人工值；多行冲突取第一条
- 禁用其他 isStart=1 记录（`.ne(id, scheduleId)` 排除自身，使用 `update(null, wrapper)` 不触发 updateTime 自动填充）

### 防护机制

| 防护 | 触发条件 | 行为 |
|------|---------|------|
| **空结果跳过（H1）** | dailyMode 且 successDetails 为空（爬取异常/token过期/表头变更/全部匹配失败） | 跳过 DB 写入，保留现有数据，ERROR 日志；respVO.message="同步成功0条，跳过DB写入保留现有数据"；Excel 照常生成供排查 |
| **isStart=1 认领（M1）** | 历史保护（已随手动接口改 daily 模式失效）：手动同步曾建 isStart=0 预览记录，job 查询条件含 isStart=1 不劫持。现在手动记录即 isStart=1，job 认领同源记录持续刷新，语义一致 |

空结果防护同时覆盖新建路径：首日空结果不会创建空壳启用记录，避免 H5 四处 `isStart=1` 查询返回空。

### 场景推演

| 场景 | 行为 |
|------|------|
| 正常日：job 8:05 建 A(isStart=1)，8:20 覆盖 A | ✓ 每天一条，H5 持续供数 |
| 手动同步 10:00（daily 模式）认领/新建今日记录 isStart=1 + 排他禁用其他 → 10:05 job 认领同一记录覆盖刷新 | H5 全程无空白窗口，数据即时生效且持续保鲜 |
| 管理员手动禁用 job 记录 | 15 分钟后 job 新建并启用新记录（想彻底停止需暂停 infra_job status=2） |
| 管理员手动启用手动记录 B | job 按最新 isStart=1 认领 B 并覆盖其数据保持新鲜（罕见边界，语义可接受） |

### 设计决策

| 决策项 | 说明 |
|--------|------|
| 手动接口行为 | **改用 daily 模式**（2026-09-07）：手动端点改调 `syncFromTencentDocsDaily(user)`，认领/新建今日 isStart=1 记录并排他禁用其他，H5 立即可见（点即上线）。原「每次同步新建 isStart=0 预览记录」流程废弃，PC 端 perCurrentSchedule「同步演出时间」按钮同样即时生效。空结果跳过保护（H1）对手动同步同样生效 |
| 今日记录识别 | isStart=1 + create_time=今天 + tenant + scenicType=1 + isArchive=0，只认领 job 自己启用的 |
| isStart 策略 | 全自动：当天记录 isStart=1，禁用其他 isStart=1（排除自身） |
| 时间窗 | 8:00-22:00（与游乐 Job 一致），cron 相位错开 5 分钟避免同时调腾讯文档 API |
| 空结果保护 | 仅空结果跳过（0条成功不写库保留现有数据）；低成功率照常覆盖 |
| Excel | 每次同步都生成（与游乐 Job 一致，OSS 清理 Job 回收） |
| tenantId 硬编码 | `SYSTEM_TENANT_ID = 125L`（可选优化：改用 `userDO.getTenantId()`） |
| 节目时长回写 | 2026-09-16 新增：文档col2有值时回写 `performance_program_detail_info.performance_duration`（幂等守卫、复用兜底SELECT作现值基线、tenant手动eq防Job的@TenantIgnore、仅更新已有详情行）。旧行为「单向：节目表→演出时间」废弃 |

### 文件结构

```
job/
└── PerformanceScheduleSyncJob.java      # Quartz Job（时间守卫 + adminSJZC LoginUser 构造）

service/agentBackend/
├── PerformanceScheduleService.java      # 接口新增 syncFromTencentDocsDaily + saveOrUpdateDailySyncResult
└── impl/
    └── PerformanceScheduleServiceImpl.java
        ├── doSyncFromTencentDocs(user, dailyMode)   # 原方法重构，阶段4按 dailyMode 分支
        └── saveOrUpdateDailySyncResult(...)          # 每日覆盖事务方法
```

### Quartz 注册（V20）

通过 Flyway 脚本 `V20__register_performance_schedule_sync_job.sql` 自动注册：

```sql
INSERT INTO public.infra_job (id, "name", status, handler_name, handler_param, cron_expression, ...)
VALUES(40, '演出时间表腾讯文档同步', 1, 'performanceScheduleSyncJob', '', '0 5/15 8-21 * * ?', ...)
ON CONFLICT (id) DO NOTHING;
```

`status=1`（NORMAL），需手动调用 `POST /admin-api/infra/job/sync` 注册到 Quartz `qrtz_*` 表。

### 注意事项

- **版本号教训**：曾用 V18，与 `V18__security_fixes.sql` 版本号冲突（Flyway 启动报 `Found more than one migration with version 18`），V19 已被 `track_visit_log` 占用，故改为 **V20**。新增迁移脚本前务必检查 `db/migration` 目录已有版本号，Flyway 版本号必须全局唯一
- **prod 部署风险**：prod 文档 `DSEt0QXdDeXNKa2JR` 列顺序相反（col0=名称、col1=地点），代码按新文档实现。空结果防护保证不会清数据，但会持续同步 0 条——prod 上线前需确认文档格式已更新为新列序
- **部署验证**：`POST /admin-api/infra/job/sync` → `PUT /admin-api/infra/job/trigger?id=40` 触发两次验证覆盖逻辑；手动同步一次验证即时生效（isStart=1 立即可见，job 后续认领覆盖）
- 手动同步（daily 模式）在认领/新建 isStart=1 记录的同一事务内排他禁用其他，H5 不再出现无启用记录的空白窗口
- detail 逻辑删除死行累积约 4800 行/天（每15分钟覆盖一次×~53行），量大但可接受，暂不清理
- 框架 `JobHandlerInvoker` 有 `@DisallowConcurrentExecution` 防 job 自身并发重叠；job 与手动接口并发仍可能（低概率，下次运行自愈）

---

## track 模块（H5访问埋点 + B端统计）

### 概述

H5 访问埋点：前端页面 onLoad 触发上报，后端记录一条流水，供 B 端运营统计（新老用户、活跃趋势、汇总卡片）。表 `track_visit_log`（V19 创建，V37 加 `page_type` 页面维度），多租户隔离（TenantBaseDO）。

**页面接入**：景区导览首页（page_type=1，5 个景区 index.vue 默认）、运营时间页（page_type=2，sjzc operation_time）、园区活动页（page_type=3，sjzc activity）。统计为**全站口径**——任何页面访问都计入 Home 统计（stats SQL 不过滤 page_type），该字段仅预留页面维度，数字会因多页面接入而变大。

### H5 上报接口

| 项目 | 说明 |
|------|------|
| 路径 | `POST /app-api/system/track/visit` |
| Controller | `controller/app/track/TrackController.java` |
| 认证 | `@PermitAll`（无需登录） |
| 租户 | `@TenantIgnore`（从请求体手动取 tenantId 写入，绕过租户上下文） |

**TrackVisitReqVO**（JSON 字段为 snake_case，`@JsonProperty` 映射）：

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| userid | String | 是 | 用户 UUID(v4)，前端生成，用户唯一标识 |
| tenant_id | Long | 是 | 租户ID（景区） |
| tenant_name | String | 是 | 租户名称（景区名） |
| is_new_user | Boolean | 是 | 是否新用户 |
| page_type | Short | 否 | 页面类型：1=景区导览 2=运营时间 3=园区活动（缺省 1，`@Min(1)`） |

写入逻辑：insert 一条 `TrackVisitLogDO`，`visitTime` 取后端入库时间，`isNewUser` 落库为 Short（0=老用户 1=新用户），`pageType` 缺省按 1 落库（`reqVO.getPageType() != null ? : 1`，与 V37 列默认值口径一致）。

**双向兼容**：旧后端+新 H5——`FAIL_ON_UNKNOWN_PROPERTIES=false`，page_type 字段被旧后端忽略不报错；新后端+旧 H5——H5 不传 page_type，service 层 null→1 兜底。

### B端统计接口

`controller/admin/track/TrackVisitLogController.java`，基路径 `/admin-api/system/track-visit-log`：

| 接口 | 方法 | 说明 |
|------|------|------|
| `/page` | GET | 访问流水分页（筛选：userid / tenantId / tenantName / isNewUser / visitTime 区间） |
| `/export-excel` | GET | 导出访问流水 Excel（筛选条件同分页） |
| `/stats/user` | GET | 新老用户统计（柱状图，按时间区间出序列） |
| `/stats/active` | GET | 活跃用户趋势（折线图，按时间区间出序列） |
| `/stats/summary` | GET | 首页汇总卡片（带时间范围时返回区间口径，否则历史累计） |

**TrackStatsReqVO**：`startTime` / `endTime`（LocalDateTime，均必填）。

**响应 VO**：

| VO | 字段 | 说明 |
|----|------|------|
| TrackUserStatsRespVO | time, newUserCount, oldUserCount | 各时段新/老用户数 |
| TrackActiveStatsRespVO | time, activeCount | 各时段活跃用户数（按 userid 去重） |
| TrackSummaryStatsRespVO | totalNewUsers, rangeNewUsers, rangeActiveUsers, rangeActiveUsersDedup | 历史累计新用户 + 区间新用户/活跃用户 + 区间活跃用户去重口径 |
| TrackVisitLogRespVO | id, userid, tenantId, tenantName, isNewUser, isNewUserText, visitTime, createTime | 流水行（isNewUserText 为"新用户/老用户"文案） |

### 统计口径（2026-11 对齐《用户访问数据统计口径规范》）

- **新老用户**：按 `is_new_user=1` 计数，`stats/user` 按时段出序列；`totalNewUsers` 为历史累计
- **活跃用户**：按 `userid` 去重计数；`rangeActiveUsers` 为区间去重活跃数，`rangeActiveUsersDedup` 为补充的去重口径字段（消除重复访问导致的虚高）
- **全站口径**：stats 所有 Mapper 方法（`countNewUsersBetween` / `countActiveUsersBetween` / `countNewUsersSince`）均**不过滤 page_type**，任何页面访问都计入 Home 统计；page_type 仅作流水维度预留，不参与聚合过滤

### 租户隔离规则

Service 层（`TrackVisitLogServiceImpl`）方法均 `@TenantIgnore` + 手动过滤（`resolveFilterTenantId`）：

| 当前登录租户 | 过滤条件 | 可见数据 |
|------------|---------|---------|
| tenant_id=1（系统租户/超管） | 不加租户过滤 | 全部景区 |
| 其他景区租户 | `eq(tenantId, 当前租户)` | 仅本景区 |

### Mapper 统计方法

| 方法 | 用途 |
|------|------|
| `countNewUsersBetween(start, end, tenantId)` | 区间新用户数（stats/user、stats/summary 区间口径） |
| `countActiveUsersBetween(start, end, tenantId)` | 区间活跃用户数（userid 去重） |
| `countNewUsersSince(null, tenantId)` | 历史累计新用户数（stats/summary 无时间范围口径） |

### 数据表（track_visit_log，V19 + V37 加 page_type）

| 字段 | 类型 | 说明 |
|------|------|------|
| id | BIGINT 自增 | 主键（序列 `track_visit_log_seq`） |
| userid | VARCHAR | 用户 UUID(v4) |
| tenant_name | VARCHAR | 景区名（前端上报） |
| is_new_user | SMALLINT | 0=老用户 1=新用户 |
| page_type | SMALLINT NOT NULL DEFAULT 1 | 页面类型：1=景区导览 2=运营时间 3=园区活动（V37 加列，存量数据自动归 1；无索引，避免大表建索引阻塞写入） |
| visit_time | TIMESTAMP | 后端入库时间 |
| tenant_id | BIGINT | 租户ID（TenantBaseDO） |

### 文件结构

```
controller/
├── app/track/
│   ├── TrackController.java            # H5 上报
│   └── vo/TrackVisitReqVO.java
└── admin/track/
    ├── TrackVisitLogController.java    # B端统计
    └── vo/（TrackVisitLogPageReqVO / TrackVisitLogRespVO / TrackStatsReqVO /
            TrackUserStatsRespVO / TrackActiveStatsRespVO / TrackSummaryStatsRespVO）

service/track/
├── TrackVisitLogService.java
└── impl/TrackVisitLogServiceImpl.java

dal/
├── dataobject/track/TrackVisitLogDO.java
└── mysql/track/TrackVisitLogMapper.java
```

---

## 自营商店营业时间腾讯文档同步 Job（selfShopSyncJob）

### 概述

从腾讯文档在线表格定时同步自营商店的开放起止时间、运营状态。Quartz 定时任务 + B 端手动端点，按 `shopping_name + service_facility_type=22` 匹配 `tenant_id=125`（世界之窗）的自营商店，更新 `shopping_facility_basic_info` 与 `shopping_facility_detail_info`。每次同步生成 Excel 结果明细上传 OSS，成功更新后清 H5 服务设施缓存。

### Quartz 配置

| 项目 | 值 |
|------|-----|
| Bean 名称 | `selfShopSyncJob` |
| infra_job id | 41 |
| Cron | `0 0/5 8-22 * * ?`（8:00-22:55 每5分钟） |
| 租户 | `@TenantIgnore` + service 内 `SELF_SHOP_TENANT_ID = 125L` 手动过滤 |
| 手动端点 | `POST /admin-api/system/shoppingFacility/syncFromTencentDocs`（ShoppingFacilityController L1008） |
| Excel | `自营商店同步结果_<yyyyMMddHHmmss>.xlsx` → OSS `jobUploadFile`（`guided-excursion/jobUploadFile/`，清理 Job 3 天回收） |

### 配置

```yaml
yudao:
  tencent-docs:
    self-shop-file-id: DTk9FSmJZV0tBaExT  # local/sit
    self-shop-sheet-id: BB08J2
```

| 环境 | self-shop-file-id | self-shop-sheet-id |
|------|-------------------|-------------------|
| local/sit | `DTk9FSmJZV0tBaExT` | `BB08J2` |
| prod | `DTEFNRVF0Vk92UEVp` | `BB08J2` |

取数范围 `A1:E50`（250 单元格，远低于 10000 上限）。

### Sheet 列结构（5列）

| 列索引 | 列名 | 数据类型 | 说明 |
|--------|------|---------|------|
| col0 | 自营商店名称 | text | 匹配键（不更新） |
| col1 | 运营时间文本 | text | **忽略**（暂不处理） |
| col2 | 开放起始时间 | time | → detail.`opening_start_time`（"HH:mm"） |
| col3 | 开放结束时间 | time | → detail.`opening_end_time`（"HH:mm"） |
| col4 | 运营状态 | text（下拉） | "运营中"→true / "暂停运营"→false → basic.`operational_status` |

### 同步逻辑

```
1. fetchSheetData(selfShopFileId, selfShopSheetId, "A1:E50")
2. 解析 gridData.rows（跳过行0=表头）
3. 空行检测: shopName 与 statusText 均为 null → break（数据结束）
4. 逐行格式校验（任一失败 → 跳过整行，记录 failReason）
5. 按 shoppingName + serviceFacilityType=22 + tenantId=125 + status=1 + deleted=0 匹配（LIMIT 1）
6. 匹配成功:
   - 更新 basic: operational_status（校验通过后必定写入）+ update_time
   - 更新 detail: opening_start_time / opening_end_time（仅非 null 时 set，null 跳过保留原值）+ update_time
7. 收集每行结果 → 生成 Excel → 上传 OSS（jobUploadFile）
8. successCount > 0 时: shoppingFacilAppCacheDAO.evictAll(125) 清 H5 服务设施缓存（失败仅日志）
9. 返回 TencentDocsSyncRespVO（message 含统计、failDetails 含非成功项）
```

### 格式校验规则（7 条，与游乐项目同步同风格）

| # | 字段 | 校验规则 | 失败 failReason |
|---|------|---------|----------------|
| 1 | shopName | 不可为空 | `"自营商店名称为空，请检查腾讯文档"` |
| 2 | shopName | length ≤ 1000 | `"商店名称超过1000字符限制(当前{n}字符)"` |
| 3 | openingStartTime | 非 null 时匹配 `HH:mm` | `"开放起始时间格式错误: {值}，应为HH:mm格式(如09:00)"` |
| 4 | openingEndTime | 非 null 时匹配同上 | `"开放结束时间格式错误: {值}，应为HH:mm格式(如18:00)"` |
| 5 | start vs end | 都非 null 时 start < end | `"开放时间逻辑错误: 起始时间({s})不应晚于或等于结束时间({e})"` |
| 6 | operationalStatus | 不可为空（null 或 `"-"` 均视为空） | `"运营状态为空，请检查腾讯文档"` |
| 7 | operationalStatus | 白名单：`"运营中"`/`"暂停运营"` | `"未知的运营状态: {值}，仅支持\"运营中\"或\"暂停运营\""` |

### 结果状态与返回

| result | 触发条件 |
|--------|---------|
| `"成功"` | 全部校验通过 + DB 更新成功 |
| `"校验失败"` | 任一校验规则不满足，整行跳过 |
| `"未匹配"` | `"数据库中不存在该自营商店，请检查商店名称是否一致"` |
| `"失败"` | 更新抛异常（failReason = 异常消息） |

message 格式：`自营商店同步完成: 共{n}项, 成功更新{n}项, 未匹配{n}项, 校验失败{n}项, 异常{n}项`。Job 返回串 `message | 结果明细: ossUrl`（与游乐/演出 Job 相同格式，`infra_job_log.result` 全链路可见）。

### Quartz 注册（V21）

通过 Flyway 脚本 `V21__register_self_shop_sync_job.sql` 自动注册：

```sql
INSERT INTO public.infra_job (id, "name", status, handler_name, handler_param, cron_expression, ...)
VALUES(41, '世界之窗-自营商店营业时间腾讯文档同步', 1, 'selfShopSyncJob', '', '0 0/5 8-22 * * ?', 0, 1000, 0, '1', NOW(), '1', NOW(), 0)
ON CONFLICT (id) DO NOTHING;
```

`status=1`（NORMAL），需手动调用 `POST /admin-api/infra/job/sync` 注册到 Quartz `qrtz_*` 表。

### 文件结构

```
job/
└── SelfShopSyncJob.java                    # Quartz Job（@TenantIgnore）

service/shoppingFacility/
├── ShoppingFacilityService.java            # 接口 syncFromTencentDocs()
└── impl/ShoppingFacilityServiceImpl.java   # 同步逻辑 + generateAndUploadResultExcel()

controller/admin/shoppingFacility/
└── ShoppingFacilityController.java         # 手动端点（L1008）
```

### 注意事项

- 自营商店 = `service_facility_type=22`（字典 `service_facility_type`）的服务设施，数据固定写 tenant 125
- col1 运营时间文本列当前忽略，如需解析再扩展
- 同步仅更新 3 个字段（operational_status / opening_start_time / opening_end_time），不影响名称、坐标、介绍等
- 同步方法未标注 `@PointSearchCacheEvict`（只清 shoppingFacilApp H5 缓存，不清点位搜索索引），点位搜索缓存靠 TTL 自愈；如需联动可补注解（注意 Job 路径租户上下文为空的问题，见下章节）

---

## 图片文字验证码（pictureWord）

### 概述

管理后台登录验证码采用 aj-captcha 的**文字点选**模式（按提示文字顺序点击图中汉字）。因库枚举限制无法用 yaml 配置启用，改为代码自定义 Bean 覆盖自动装配。

**位置**：`yudao-module-system/.../framework/captcha/config/YudaoCaptchaConfiguration.java`

### 实现方式

```java
@Bean
@Primary
public CaptchaService captchaService(AjCaptchaProperties prop) {
    Map<String, String> config = new HashMap<>(8);
    config.put(Const.CAPTCHA_TYPE, "pictureWord");    // 文字点选模式
    config.put(Const.CAPTCHA_INIT_ORIGINAL, "true");  // 跳过底图初始化（pictureWord 用不到）
    // 其余水印/边框等参数继承 AjCaptchaProperties
    return new CaptchaService(config);
}
```

另定义 `@Primary CaptchaCacheService`（Redis 缓存）替换内置本地缓存。

### 为什么不用 aj.captcha.type 配置

`AjCaptchaProperties.type` 是 `CaptchaTypeEnum` 枚举，**不含 pictureWord**；配置 `aj.captcha.type=pictureWord` 无法绑定，启动报错。故在配置类里 `config.put(CAPTCHA_TYPE, "pictureWord")` 硬指定。

### 注意事项

- 升级 aj-captcha 版本时检查 `CaptchaTypeEnum` 是否已含 pictureWord；若支持可改回 yaml 配置并删除自定义 Bean
- 验证码获取/校验走 aj-captcha 标准端点（`/admin-api/system/captcha/get`、`/admin-api/system/captcha/check`），前端需配合文字点选组件

---

## 点位搜索缓存自动清除（@PointSearchCacheEvict）

### 概述

点位数据（景点/服务设施/演出节目/游乐项目等）增删改后需同步清除 H5 全点位搜索索引缓存（`h5_point_search_index:{tenantId}`），否则 TTL 内 H5 搜索持续返回旧数据。通过注解 + AOP 统一处理。

**位置**：`yudao-module-system/.../service/search/`
- `PointSearchCacheEvict.java` — 注解（属性 `tenantId`：SpEL 表达式，如 `#reqVO.tenantId`，默认空）
- `PointSearchCacheEvictAspect.java` — 切面（`@Aspect @Order(1)`）

### 机制

| 项 | 说明 |
|----|------|
| 拦截目标 | 标注 `@PointSearchCacheEvict` 的方法 |
| 清除目标 | `h5_point_search_index:{tenantId}`（`PointSearchCacheDAO.evict`） |
| tenantId 解析 | ① 注解 `tenantId` SpEL（按方法参数名）；② 为空时取 `TenantContextHolder.getTenantId()` |
| 执行时机 | `@Around`：先 `proceed()` 执行业务写，**正常返回后**才清缓存 |
| 异常行为 | 业务抛异常 → 不清缓存（数据未变更）；SpEL 解析出非数字 → 抛 IllegalStateException |
| 清除失败 | 仅 ERROR 日志，不影响业务写（缓存有 TTL 兜底） |
| 切面顺序 | `@Order(1)` 高于事务切面 → **事务提交后才清**，避免"清缓存后、提交前"并发请求把旧数据装回缓存 |

### 注解应用点（5 个 Service，18 个写方法）

| Service | 处数 | 方法 |
|---------|------|------|
| `ScenicSpotServiceImpl` | 3 | 景点新增/更新/删除 |
| `ShoppingFacilityServiceImpl` | 3 | 服务设施新增/更新/删除 |
| `PerformanceProgramServiceImpl` | 3 | 演出节目新增/更新/删除 |
| `AmusementProgramServiceImpl` | 3 | 游乐项目新增/更新/删除 |
| `PerformanceScheduleServiceImpl` | 6 | 演出时间保存、启停、归档、删除、Excel 导入、**腾讯文档同步 syncFromTencentDocs** |

### 使用示例

```java
@PointSearchCacheEvict                          // tenantId 取当前登录租户
@Transactional(rollbackFor = Exception.class)
@Override
public CommonResult<String> updateBasicInfo(...) { ... }
```

### 注意事项

- 18 处注解均未指定 SpEL 属性，租户全部取当前上下文。**B 端接口路径**（请求头 tenant-id）解析正常；**Quartz Job 路径** `JobHandlerInvoker` 不设置 TenantContextHolder → 取值为 null，切面 WARN「解析不到 tenantId，跳过清除」——演出时间同步 Job 每日覆盖后点位搜索缓存实际靠 TTL（约30分钟）自愈，B 端手动同步接口则会即时清除
- 游乐项目同步、自营商店同步方法未标注本注解（自营商店只清 shoppingFacilApp H5 缓存），同样依赖 TTL 自愈
- 新增点位相关写方法时记得标注本注解；跨租户写入场景用 SpEL 指定，如 `@PointSearchCacheEvict(tenantId = "#tenantId")`

---

## checkinRecommend 模块（打卡推荐）

### 概述

维护一组"打卡推荐"景点（B 端配置，H5/第三方 Kedn 接口消费）。表 `checkin_recommend`（V2），设计为**每租户仅一条有效记录**，`spot_id` 字段以 JSONB 存景点 ID 列表。

### 数据表（checkin_recommend，V2）

| 字段 | 类型 | 说明 |
|------|------|------|
| id | BIGSERIAL | 主键 |
| spot_id | JSONB | 景点ID列表（`List<Long>`） |
| status | SMALLINT | 1=启用 0=停用（默认1） |
| tenant_id | BIGINT | 租户ID |
| deleted/create_time/update_time/creator/updater | - | 标准字段 |

### 接口

`/admin-api/system/checkin-recommend/`（CheckinRecommendController）：

| 接口 | 方法 | 说明 |
|------|------|------|
| `/save` | POST | 新增打卡推荐（body：`{spotId: [...]}`） |
| `/getList` | POST | 获取打卡推荐列表（正常仅返回一条，含景点名逗号拼接） |
| `/updateStatus` | POST | 更新生效状态（body：`{id, status}`） |
| `/getCheckInRcommentScenicSpotList` | POST | 获取本租户景点下拉（spotId+spotName，pageSize=1000） |

### 业务逻辑

- **save**：先查全部记录，存在则逻辑删除第一条（保证仅一条有效），再 insert 新记录（spotId 列表整体存 JSONB）
- **getList**：查未删除记录取第一条，关联 `scenic_spot_base_info`（`in(spotId)`）查景点名，逗号拼接为 `spotName` 返回
- **updateStatus**：按 id 更新 status（启用/停用）
- **getCheckInRcommentScenicSpotList**：调 `scenicSpotService.getScenicSpotList`（pageSize=1000）转换为 spotId/spotName 精简列表，供 B 端选择景点

### 文件结构

```
controller/admin/checkinRecommend/
├── CheckinRecommendController.java
└── vo/（CheckinRecommendSaveReqVO / CheckinRecommendReqVO / CheckinRecommendRespVO / CheckinRecommendScenicRespVO）

service/checkinRecommend/
├── CheckinRecommendService.java
└── impl/CheckinRecommendServiceImpl.java

dal/
├── dataobject/checkinRecommend/CheckinRecommendDO.java
└── mysql/checkinRecommend/CheckinRecommendMapper.java
```

### 关联消费方

Kedn 第三方接口 `getCheckInData`（`/app-api/system/kedn/getCheckInData`）读取打卡推荐数据返回给第三方（详见「Kedn 第三方接口」章节）。

---

## nearbyPerformances 模块（在它附近）

### 概述

H5「在它附近」入口：按用户位置返回附近全部类型的演出节目数据。实现为 `WindowTheWorldController` 演出列表的**委托包装**，仅两个默认参数不同。

### 接口

| 项目 | 说明 |
|------|------|
| 路径 | `POST /app-api/system/nearbyPerformances/getNearbyPerformances` |
| Controller | `controller/app/nearbyPerformances/NearbyPerformancesController.java` |
| 认证 | `@PermitAll` |
| 租户 | `@TenantIgnore` |

**NearbyPerformancesDataReqVO**（仅 2 个必填字段）：

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| lat | Double | 是 | 纬度 |
| lng | Double | 是 | 经度 |

### 委托逻辑

```java
WindowTheWorldDataReqVO wReqVO = new WindowTheWorldDataReqVO();
BeanUtils.copyProperties(reqVO, wReqVO);     // 仅复制 lat/lng
wReqVO.setPerformanceType(99);               // 默认查全部节目类型
wReqVO.setSortType(2);                       // 默认按距离排序（离我最近）
return windowTheWorldDataService.getWindowTheWorldData(wReqVO);
```

即：不筛节目类型、按距离升序，其余逻辑（生效时间表、当日排班、距离/步行时间计算、多地点 TimeData 等）全部复用 `getWindowTheWorldData`。模块内遗留的 `NearbyPerformancesService`（原始实现）已弃用（Controller 中调用被注释）。

### 相关接口：查看附近（getDataNearWorldWindow）过滤规则

`WindowTheWorldController` 的 `POST /app-api/system/windowTheWorld/getDataNearWorldWindow`（查看附近，`DataNearWorldWindowReqVO`）返回演出/景点/游乐/购物四类附近数据，2026-09 起新增两条过滤（`WindowTheWorldDataServiceImpl.getDataNearWorldWindow`，commit 9ecfd385 / e12a79f3）：

| 过滤 | 适用数据 | 规则 |
|------|---------|------|
| 暂停运营过滤 | 景点 / 游乐 / 购物 | 查询条件加 `.eq(operationalStatus, true)`，暂停运营点位不返回 |
| 当日无演出过滤 | 演出节目 | 逐节目标记 `operatingToday`：存在生效中时间表且命中当日排班才置 true；`!operatingToday` 的节目 `continue` 直接过滤（无生效时间表或当日无排班的节目不返回） |

> 注意区分：`getNearbyPerformances`（在它附近）委托 `getWindowTheWorldData`（无上述过滤）；`getDataNearWorldWindow`（查看附近）才有这两条过滤。

## 沙坡头游乐项目三方状态同步（scenicItemStatusSyncJob）

### 概述

从三方接口 `http://reportapi.spttour.com:9068/tktJava/WxService/sendScenicItemStatus`（无鉴权 GET）定时拉取沙坡头（tenant_id=130）游乐项目实时状态，按 `amusement_program_basic_info.external_item_code` 匹配，覆写 `operational_status` + `external_operational_status` + detail 表 `waiting_time`。

### 🔒 口径冻结（2026-09-30 用户确认）

**所有运营状态逻辑以第三方接口返回为准，同步无条件全量覆写**。禁止恢复任何「stopped-sale 冻结跳过」逻辑（曾因 B端 编辑写入 stopped-sale 导致 8 条记录永久卡死、feed 恢复后无法自愈，2026-09-30 已删除）。B端 可编辑运营状态，但 8:00-20:00 内 ≤5 分钟会被同步覆写——属预期行为。

### 关键组件

| 组件 | 位置 | 说明 |
|------|------|------|
| `ScenicItemReportClient` | `util/spt/` | OkHttp 拉取三方 JSON（连接10s/读15s超时） |
| `ScenicItemStatusSyncJob` | `job/` | Quartz，cron `0 0/5 8-20 * * ?`，时间守卫 >20:01 跳过，`@TenantIgnore` |
| `syncFromSptReport()` | `AmusementProgramServiceImpl` | 解析→按 code 批量查映射→逐行独立事务写库→gap 表记录未匹配项 |
| 手动端点 | `POST /admin-api/system/amusementProgram/syncFromSptReport` | 仅 tenant 130 可触发 |

### 同步语义

| feed status | operational_status | external_operational_status |
|-------------|--------------------|------------------------------|
| normal | true | normal |
| suspended | false | suspended |
| stopped-sale | false | stopped-sale |
| 未知值 | 跳过整条（防御） | 不变 |
| 已映射但不在 feed | false | suspended（waiting_time 置 null） |

### 映射与 gap

- V23 初始化 23 条映射（20 条按 amusement_id + 3 条按名称 LIKE：飞黄腾达单绳 54716、传奇乐园返程站 49472、黄河园区站 88710）
- 三方 code 无对应记录 → 写入 `amusement_external_sync_gap` 表（UPSERT，每轮刷新 last_seen_at）
- 279bkzhp/360cwzhp 两个组合票 code 属票务非游乐项目，**故意不映射**

### 部署注意

1. Quartz 注册：V24 插入 `infra_job` id=42 后需手动调 `POST /admin-api/infra/job/sync`（先 sync 再 trigger，直接 trigger 报 `JobPersistenceException: The job ... does not exist`）
2. 验证：触发后按 code 对比 feed 与 B端 `getAmusementProgramBasicInfo` 返回的 op/ext；观察 `infra_job_log`
3. `normalizeExt`（H5）：tenant 130 项目 ext 为 null 时显示 suspended——未映射项目无三方状态属预期

---

## 松花湖服务设施 GCJ-02 直通补配（2026-10 修复）

### 问题

松花湖（132）上线即全模块 GCJ-02 直通（已入 `GCJ02_PASSTHROUGH`），但 `SHOPPING_GCJ02_PASSTHROUGH` 漏配 132。导致服务设施 H5 链路（`ShoppingFacilAppServiceImpl` 列表/详情）判定 `keepGcj02=false`，用坐标配置表 WGS-84 覆盖业务表 GCJ-02 返回；H5 高德底图原样上图 → 服务设施 marker 及导航终点偏移数百米。景点/游乐走 `isGcj02Passthrough`（132 已在集合内）不受影响。

### 修复

| 文件 | 修改内容 |
|------|---------|
| `ScenicTenantConstants.java` | `SHOPPING_GCJ02_PASSTHROUGH` 加入 `SONGHUAHU_TENANT_ID`（Set.of(130, 128, 132)），javadoc 注明漏配原因 |
| `ScenicTenantConstantsTest.java` | 新增 132 Long/String 两条断言锁死配置 |

### 行为变化（仅 132）

| 链路 | 修复前 | 修复后 |
|------|--------|--------|
| H5 服务设施列表/详情 lat/lng | 坐标表 WGS-84（偏移） | 业务表 GCJ-02（与景点/游乐一致） |
| H5 服务设施导航（isGcj02:true） | 终点偏移 | 正确 |

- 128/130/125 等其他租户行为不变（断言回归通过 18/18）
- 坐标配置表 132 服务设施残留 WGS-84 记录不再被读侧使用，address 字段照常返回，无需刷数
- 部署后需清 H5 服务设施缓存：`h5_shopping_detail:132:*`（TTL 1h±10min）与列表缓存（30min±5min），否则验证仍见旧响应
- 遗留取舍：服务设施按距离排序时用户定位（WGS-84）对 GCJ-02 点位有系统误差，与 130 直通模式一致，不属本次范围

---

## GraphQL 对外多语言接口（世界之窗）

### 概述

为第三方智能体提供世界之窗（tenantId=125）数据的 GraphQL 查询接口，单端点 `/app-api/graphql`（HTTP POST），免登录、免租户头，按 `scenicType` 字典映射租户。共 1 个 ping + 8 个数据查询，支持多语言（zh 原文 / en 翻译管道），全量列表不分页。

### 接口清单

| 查询 | 参数 | 说明 |
|------|------|------|
| `hello(name)` | name 默认 "World" | 连通性测试 |
| `amusementRides(scenicType, operationalStatus, lang)` | lang 默认 "zh" | 游乐项目全量列表（可按运营状态过滤） |
| `performancePrograms(scenicType, lang)` | - | 演出节目列表（含 performanceTimes 当日场次） |
| `scenicSpots(scenicType, lang)` | - | 景点列表 |
| `shoppingFacilities(scenicType, serviceFacilityType, operationalStatus, lang)` | - | 服务设施列表（可按类型/运营状态过滤） |
| `caterings(scenicType, lang)` | - | 餐饮列表 |
| `shops(scenicType, lang)` | - | 商店列表 |
| `activeAnnouncement(scenicType, platformType, lang)` | platformType 默认 1 | 当前生效公告（空时返回空数组） |
| `operationInfo(scenicType, month, lang)` | month 格式 YYYY-MM | 月度运营信息（无数据返回空对象） |

所有查询 `scenicType: Int!` 必填、`lang: String! = "zh"`；未配置白名单的景区/语言一律抛 `GraphqlRequestException`（由 `GraphqlRequestExceptionResolver` 转 GraphQL error）。

### 第三方调用规范（可直接交付第三方对接）

#### 调用方式

| 项 | 规范 |
|----|------|
| 端点 | `POST /app-api/graphql`（测试环境完整地址如 `http://{host}:{port}/app-api/graphql`；生产 Nginx「去前缀」部署时为 `/graphql`，见 `yudao.graphql.alias-path`） |
| 协议 | 标准 GraphQL over HTTP，请求体 JSON：`{"query": "...", "variables": {...}, "operationName": "..."}`（operationName 可省） |
| 请求头 | 仅需 `Content-Type: application/json`；**免登录、免租户头**（无需 Authorization / tenant-id），URL 无需携带任何参数 |
| 鉴权 | 无（demo 阶段白名单放行）；限流：单 IP 100 QPS，超限返回 429 |
| 传输 | 仅 HTTP POST（WebSocket/GraphiQL 已关闭），GET 不支持 |

#### 通用参数规则

| 参数 | 类型 | 必填 | 规则 |
|------|------|------|------|
| `scenicType` | `Int!` | 是 | 景区类型，经字典映射租户；当前白名单仅 `1`（世界之窗） |
| `lang` | `String!` | 否（默认 `"zh"`） | 语言白名单：`zh`（原文）/ `en`（翻译管道，千问 LLM；翻译失败自动回退 zh 原文） |
| `month` | `String!` | operationInfo 必填 | 格式严格 `YYYY-MM`（如 `2026-11`），不足补零 |
| `operationalStatus` | `Boolean` | 否 | `true` 运营中 / `false` 暂停（amusementRides、shoppingFacilities） |
| `platformType` | `Int` | 否（默认 `1`） | `1` 智能体 / `2` H5（activeAnnouncement） |

#### 响应与错误格式

成功（字段自选，`data` 内为请求字段）：

```json
{"data":{"amusementRides":[{"amusementId":94087,"amusementName":"空中花园","areaIdValue":"亚洲区"}]}}
```

业务/参数错误（HTTP 200，`data` 为 null，`extensions.classification` 区分 `BAD_REQUEST`/`INTERNAL_ERROR`）：

```json
{"errors":[{"message":"不支持的景区类型: 999","locations":[],"path":["amusementRides"],"extensions":{"classification":"BAD_REQUEST"}}],"data":null}
```

| 错误 message | 触发条件 |
|--------------|----------|
| `不支持的景区类型: {x}` | scenicType 不在白名单 |
| `该景区不支持的语言: {x}` | lang 不在该景区语言白名单 |
| `月份格式必须为 YYYY-MM: {x}` | operationInfo month 格式非法 |
| GraphQL 标准校错 | query 语法错/必填变量缺失（schema 层，如 `Variable '$s' of required type 'Int!' was not provided`） |

#### 调用示例（第三方标准写法）

```bash
curl -X POST http://127.0.0.1:8000/app-api/graphql \
  -H 'Content-Type: application/json' \
  -d '{"query":"query($s: Int!, $l: String!){ amusementRides(scenicType: $s, lang: $l){ amusementId amusementName areaIdValue operationalStatus } }","variables":{"s":1,"l":"en"}}'
```

完整 23 用例（8 查询 zh/en 双语 + 过滤 + 错误场景）见 `docs/graphql-demo/graphql-demo.sh` / `graphql-demo.http`。

#### 数据时效与字段语义（第三方需知）

- 列表查询不分页、全量返回；过滤参数（operationalStatus/serviceFacilityType）在服务端内存过滤
- 缓存时效：演出 5 分钟、其余列表 30 分钟（含随机抖动）；B端数据变更即时失效——第三方无需自行去重/轮询退避
- 翻译范围：短文本字段（名称/区域/类型/公告内容/活动文案）参与翻译；长文本（游客须知、演出介绍等）不翻译，始终返回中文原文
- `activeAnnouncement` 无生效公告返回 `[]`；`operationInfo` 无数据返回**空对象**（`calendarOverrides`/`dayHours`/`dayActivities` 均为 `[]`，不返回 null，第三方按空列表处理）
- Long 型 ID 在 GraphQL 中为 `ID` 标量（Announcement.id、OperationActivity.id），按字符串处理
- operationInfo 为展平结构：`calendarOverrides`（rest/work/paused 标记）/ `dayHours`（营业时间+夜场入园）/ `dayActivities`（按日聚合活动），均按日期升序

### 架构

```
POST /app-api/graphql
  → spring-graphql（schema: classpath:graphql/**，9 个 .graphqls）
  → ScenicSpotGraphqlController（@QueryMapping 纯委托层，全查询 @TenantIgnore + @RateLimiter(100/s/IP)）
  → GraphqlQueryServiceImpl（校验 → 组装 ReqVO → 缓存读穿 → 响应转换）
      ├─ GraphqlLangValidator（yudao.graphql.scenics 白名单 + 月份格式校验）
      ├─ GraphqlListCacheDAO（多语言列表缓存，见下）
      ├─ GraphqlTranslationServiceImpl（非 zh：千问 LLM 批量翻译回填）
      └─ 既有 B端 Service（getScenicTypeFirstPart 解析租户、H5 App Service 直查 DB）
```

- Controller：`controller/open/graphql/ScenicSpotGraphqlController.java`（不属于 @RequestMapping 体系，不受 controller.app 包前缀规则影响）
- 查询实现：`service/graphql/impl/GraphqlQueryServiceImpl.java`
- 限流：`@RateLimiter(count = 100, timeUnit = TimeUnit.SECONDS, keyResolver = ClientIpRateLimiterKeyResolver.class)`

### 配置

```yaml
spring:
  graphql:
    http:
      path: /app-api/graphql
    schema:
      locations: classpath:graphql/**
    graphiql:
      enabled: false
    websocket:
      enabled: false

yudao:
  graphql:
    warmup-enabled: false   # 启动预热（sit 覆盖为 true，prod 关闭）
    alias-path: /graphql    # 「去前缀」别名端点（YudaoGraphQlAliasConfiguration 注册路由），供反向代理整段替换 /app-api 的部署方式；置空关闭
    scenics:
      - scenic-type: 1      # 世界之窗
        langs: [zh, en]
```

sit 环境 `application-sit.yaml` 已放行 `/app-api/graphql`（permit-all-urls + ignore-urls）。

### 多语言缓存设计（GraphqlListCacheDAO）

| 项 | 说明 |
|----|------|
| Key 格式 | `{prefix}:{tenantId}[:{keyParts}]:{lang}`，前缀见 `RedisKeyConstants.H5_GRAPHQL_*` |
| keyParts | announcement=[platformType]、operationInfo=[month]，其余无 |
| zh 路径 | 分布式锁防击穿（`lock:h5:graphql_list:{prefix}:{tenantId}[:parts]`）→ 锁内回源 DB → 空值占位防穿透（120s）→ 随机过期防雪崩 |
| 非 zh 路径 | 先读语言缓存 → miss 时取 zh 列表（锁内）→ 锁外批量翻译 → 翻译成功无锁写语言缓存（幂等） |
| 翻译失败 | 返回 zh 原文，不写语言缓存（避免污染） |
| Redis 异常 | 读失败降级直查 DB；写失败仅记日志返回 DB 数据 |
| 随机过期 | jitter = min(300s, TTL/5)（短 TTL 缩放，performance 300s TTL 时 ±60s） |

| 业务 | 前缀 | TTL |
|------|------|-----|
| 游乐/景点/服务设施/餐饮/商店 | h5_graphql_{amusement,scenic_spot,shopping_facility,catering,shop} | 1800s |
| 演出 | h5_graphql_performance | 300s（准实时，随演出时间表同步失效） |
| 公告 | h5_graphql_announcement:{tenantId}:{platformType} | ANNOUNCEMENT_EXPIRE_SECONDS |
| 运营信息 | h5_graphql_operation_info:{tenantId}:{month} | 1800s |

### 缓存失效（evict）接线

统一模式：各 B端 Service 私有 `evictGraphqlCacheAfterCommit(tenantId)`（事务提交后执行 + 500ms 延迟双删 + 失败仅日志）。

| 写入源 | 站点 | 失效范围 |
|--------|------|---------|
| AmusementProgramServiceImpl 增/删/改/Excel/腾讯同步 | H5 + GraphQL | evictAll(H5_GRAPHQL_AMUSEMENT, tenantId, null) |
| PerformanceProgramServiceImpl 增/删/改 | H5 + GraphQL | performanceProgramCacheDAO + graphQlListCacheDAO 双清 |
| PerformanceScheduleServiceImpl（agentBackend）保存/启停/归档/删除/导入/腾讯同步 | H5 + GraphQL | 同上（演出缓存） |
| ScenicSpotServiceImpl 增/删/改 | GraphQL | h5_graphql_scenic_spot |
| ShoppingFacilityServiceImpl 增/删/改/自营商店同步 | GraphQL | h5_graphql_shopping_facility |
| CateringProgramServiceImpl 增/删/改 | GraphQL | h5_graphql_catering |
| ShopManageServiceImpl 增/删/改 | GraphQL | h5_graphql_shop |
| AnnouncementServiceImpl 增/删/改/状态切换 | GraphQL | h5_graphql_announcement（全平台通配） |
| OperationInfoServiceImpl 设营业时间/活动增删 | GraphQL | h5_graphql_operation_info（全月份） |
| HolidaySyncServiceImpl 节假日同步 | GraphQL | evictAllTenants（跨租户 pattern：h5_graphql_operation_info:*） |

### 翻译字段白名单（GraphqlTranslatable）

短文本参与翻译，长文本（游客须知/介绍等）不翻译。各 VO 实现 `extractTranslatableTexts`/`applyTranslatedTexts`（两次调用顺序必须一致，null 字段跳过）：

| VO | 可翻译字段 |
|----|-----------|
| AmusementRidesRespVO | amusementName、areaIdValue |
| PerformanceProgramGraphqlRespVO | performanceName、performanceIntroduction、areaName、performanceLocationName + 嵌套 performanceTimes[].performanceLocationName |
| ScenicSpotGraphqlRespVO | spotName、areaIdValue |
| ShoppingFacilityGraphqlRespVO | shoppingName、areaIdValue、serviceFacilityTypeValue |
| CateringGraphqlRespVO | cateringName、areaIdValue |
| ShopGraphqlRespVO | shopName、shopIntroduction、areaIdValue |
| AnnouncementGraphqlRespVO | content、platformTypeValue |
| OperationInfoGraphqlRespVO | 嵌套 activities 的 title、dateRange、description |

### 启动预热（GraphqlWarmupRunner）

`service/graphql/GraphqlWarmupRunner.java`：`yudao.graphql.warmup-enabled=true` 时启动后异步按 景区×语言 白名单预热全部 8 个查询缓存（当前月份、platformType=1），单项失败不中断，不阻塞启动。

### schema 细节

- Long id 用 GraphQL `ID` 标量（Announcement.id、OperationActivity.id）
- operationInfo 的 H5 Map 结构展平为带 date 的列表（GraphQL 无 JSON 标量）：calendarOverrides/dayHours/dayActivities + 嵌套 OperationActivity，日期升序
- amusements/shoppingFacilities 缓存全量、内存过滤 operationalStatus/serviceFacilityType

### 单元测试

| 测试类 | 数量 | 覆盖 |
|--------|------|------|
| `dal/redis/h5/graphql/GraphqlListCacheDAOTest` | 16 | zh 读穿（命中/占位/回源/降级）、非 zh 翻译路径、evictAll/evictAllTenants、keyParts 拼接、jitter 缩放 |
| `service/graphql/GraphqlLangValidatorTest` | 9 | 白名单/月份格式 |
| `service/graphql/impl/GraphqlTranslationServiceImplTest` | 9 | 提取顺序/回填/失败回退/数量不匹配/全原文判定 |
| `controller/open/graphql/ScenicSpotGraphqlControllerTest` | 10 | @GraphQlTest 切片：参数绑定 + 响应映射 + 默认值 |
| `service/amusementRides/impl/AmusementRidesGraphqlCacheTest` | 1 | 直查 DB + operationalStatus 内存过滤 |

### 顺带修复的既有 bug

| Bug | 修复 |
|-----|------|
| `OperationMonthCacheDAO.evictMonthByTenant` 把含 `*` 的 pattern 传给 `redisTemplate.delete`（字面删除永远删不到月缓存） | 改 `evictByPattern` + 500ms 延迟双删 |
| `GraphqlListCacheDAO` zh 路径缓存写失败会 500（DB 数据已取到仍抛出） | 写失败仅日志，返回 DB 数据 |
| `GraphqlListCacheDAO` 曾误用父类 `writeListCache`（固定 ±300s jitter 对 300s TTL 产生负过期） | `writeListCacheJitter`（jitter=min(300, TTL/5)） |
| H5 App 服务 `calculateDistanceWithBaidu` 对 null 用户定位直接 NPE（scenicSpots/shoppingFacilities/caterings 三处，GraphQL 无定位调用/H5 不传定位均会 500） | `CateringRidesServiceImpl`/`ShoppingFacilAppServiceImpl`/`WindowTheWorldDataServiceImpl` 三处加空坐标保护返回 `NaN`（下游既有 NaN→0 归一） |

### 第三方调用模拟程序（docs/graphql-demo/）

- `graphql-demo.sh [BASE_URL]`：模拟第三方视角全量回归（免登录/免租户头，标准 GraphQL POST）；hello×2 + 8 查询 zh/en 双语 + operationalStatus 过滤 + 3 错误场景，逐用例断言与 PASS/FAIL 汇总（依赖 curl+jq）
- `graphql-demo.http`：IDEA HTTP Client 版（`@base_url` 变量），供人工调试
- 本地起服务即可验证：local profile 直连测试 PG + 本机 Redis，`/app-api/graphql` 已在 base application.yaml 的 permit-all-urls / tenant ignore-urls 放行
- 2026-11-04 本地实测 23/23 通过：amusementRides 25 条、scenicSpots 88 条、shoppingFacilities 49 条、performancePrograms 25 条、caterings/shops 5 条（DB 现存测试数据）、operationInfo 2026-11 展平结构 + en 翻译生效

### 迁移说明

- GraphQL 游乐缓存从 `AmusementRidesCacheDAO.getGraphqlList`（旧键 `h5_amusement_list:{tenantId}:graphql:{scenicType}`）迁移至通用 `GraphqlListCacheDAO`；旧键为孤儿（30 分钟自灭），无需清理
- `AmusementRidesServiceImpl.getAmusementRidesList(Integer, Boolean)` 去缓存化（直查 DB 供 GraphQL dbSupplier），H5 详情缓存 `getDetail/getList` 保留
- `AmusementRidesCacheDAOTest`（6 个 getGraphqlList 测试）已迁移至 `GraphqlListCacheDAOTest`

### 部署验证清单

1. `application-sit.yaml`：`/app-api/graphql` 已在 permit-all-urls + tenant ignore-urls；`yudao.graphql.warmup-enabled: true`
2. 启动日志确认预热完成（`[warmupScenic][预热完成, scenicType=1, lang=..., queries=8]`）
3. B端 CRUD → GraphQL 查询即时反映（缓存已 evict）
4. 演出时间表腾讯 Job 同步后 GraphQL performancePrograms ≤300s 内更新（300s TTL + evict 双保险）
5. 限流验证：单 IP >100 QPS 触发 429
6. 非白名单参数返回 GraphQL error（不支持的景区类型/语言/月份格式）
7. 翻译失败（千问不可用）时返回 zh 原文，不写语言缓存

## tencentcloud-sdk-java-common 版本钉住（构建稳定性，2026-11 修复）

### 背景：LATEST 追新导致 Jenkins 构建随机失败

- `yudao-module-ai` → agents-flex 系列依赖 → `agents-flex-llm-tencent:1.0.5` / `agents-flex-image-tencent:1.0.5` 把 `com.tencentcloudapi:tencentcloud-sdk-java-common` 声明为 **`<version>LATEST</version>`**
- LATEST 每次构建都查各仓库元数据取最新版；腾讯发新版 + 公有镜像 jar 同步滞后时（如 3.2.52：华为云 pom 已同步、jar 404），`mvn clean package` 解析 jar 失败 → Jenkins 随机挂
- 项目代码不直接使用该构件，仅 agents-flex 腾讯适配器运行时经其调腾讯云 API（签名/HTTP/序列化基础包）

### 处置：根 pom dependencyManagement 钉住 3.2.51

- 根 `pom.xml` `<dependencyManagement>` 显式声明 `tencentcloud-sdk-java-common:3.2.51`，覆盖传递的 LATEST
- 选 3.2.51：截至钉住时是**华为云/阿里云镜像 jar 均完整**的唯一新版（3.2.50/3.2.51 双镜像完整；3.2.52 华为云 pom 有 jar 无）
- 不新增/移除 jar，classpath 内容不变，仅锁版本

### ⚠️ 注意事项（升级前必读）

1. **升级 agents-flex 时**：新版腾讯适配器若要求更新版 common 的新 API，钉住的 3.2.51 会压住版本导致 `NoSuchMethodError`/编译错——需同步调高或移除根 pom 钉版本
2. **新引入腾讯云服务 SDK 时**（如 `tencentcloud-sdk-java-hunyuan`）：其传递携带的 common 同样会被压到 3.2.51，遇到兼容问题调整根 pom 版本号
3. **想升级 common 版本时**：先用 curl 确认目标版本在华为云与阿里云镜像 **jar 均完整**（曾出现 pom 已同步、jar 未同步的窗口期），再改根 pom 版本号
4. 验证命令：`mvn -pl yudao-module-ai dependency:tree -Dincludes=com.tencentcloudapi:tencentcloud-sdk-java-common`（应显示 `jar:3.2.51:compile` 而非追新）

---

## 运营活动 updateTime 不刷新修复（2026-11）

### 问题

B 端活动管理：编辑活动、切换「是否立即生效」后，`update_time` 不刷新——停留在创建时刻（或上次月历惰性校正时刻），详情弹窗「更新时间」随之失真。

### 根因

`OperationInfoServiceImpl` 两个更新入口都是「`selectById` 查出实体 → 改字段 → `updateById(entity)`」：

```
selectById 带出旧 updateTime（非 null）
  → MyBatis-Plus DefaultDBFieldHandler.updateFill 只在字段为 null 时才填充
  → 旧值非 null → 不填充 → 旧 updateTime 原样写回
```

日志实证（2026-11-09）：id=8 当天被编辑 3 次，update_time 始终 = 创建时刻 15:44:41；SQL 参数可见旧值回写。

### 修复（2 处，各 1 行 `entity.clean()`）

| 位置 | 方法 | 修改 |
|------|------|------|
| saveActivity 更新分支 | `OperationInfoServiceImpl.java` | `updateById` 前加 `entity.clean()` |
| updateActivityImmediate | 同文件 | 同款 |

`BaseDO.clean()` 为框架现成方法，清空 creator/createTime/updater/updateTime 四个审计字段：

| 字段 | clean 后 | updateById 行为 |
|------|---------|----------------|
| updateTime/updater | null → updateFill 重新填充 | SET 子句写当前时间/当前用户 |
| createTime/creator | null（INSERT fill，不参与 updateFill） | null 不进 SET 子句，顺带修掉「更新时原样回写 create_time/creator」 |

### 不改动：月历惰性校正路径

月历惰性校正（getAppMonthInfo 内按月兜底重算 status 的 `new OperationActivityDO()` 路径）行为本来就正确（新 DO 审计字段全 null，updateFill 正常填充），**勿动**。

### 相关但独立（不在本次范围）

updater 字段的 JSON 转义脏污（`149` → `"149"` → `"\"149\""` 累积转义）：`JsonbStringTypeHandler` 以 `@MappedTypes(String.class)` 全局注册（application.yaml type-handlers-package），把 String 包成 `PGobject(jsonb)` 写 varchar 列所致，属全局问题，单独立项处理。

### 验证

1. `mvn compile -pl yudao-module-system -am` 通过
2. 重启后端（Java 改动）
3. UI 编辑活动 → 查库：update_time = 编辑时刻、updater = 当前用户
4. 「是否立即生效」切换 → update_time 同样刷新
5. 详情弹窗「更新时间」随之变化
6. SQL 日志确认 UPDATE 的 SET 子句不再含 create_time/creator

---

## 运营活动导出 Excel 增强（2026-11）

### 需求

活动管理导出 Excel 两项增强：
1. 新增「活动链接」列，位置在「活动图片」列前
2. Excel 整体居中（表头 + 内容，水平 + 垂直）

### 修改文件（4 处）

| 文件 | 修改内容 |
|------|---------|
| `ActivityExportVO.java` | statusText 与 image 之间插入 `link` 字段（仅 `@ExcelProperty("活动链接")`，无 @ColumnWidth） |
| `OperationInfoController.java` | exportActivity 的 `ExcelUtils.write` 追加第二个 WriteHandler `buildCenterAlignmentStrategy()`；新增私有构建方法；补 cn.idev.excel（WriteCellStyle/WriteFont/HorizontalCellStyleStrategy）+ POI（FillPatternType/IndexedColors/HorizontalAlignment/VerticalAlignment）import |
| `OperationInfoServiceImpl.java` | exportActivity 循环补 `vo.setLink(neutralizeExcelFormula(item.getLink()))`；`vo.setTitle` 改走中和；新增私有方法 `neutralizeExcelFormula` |
| `ActivityExportExcelWriteTest.java` | 新增 LINK_COLUMN_INDEX=5、IMAGE_COLUMN_INDEX 5→6；写路径加居中策略；断言补链接列自适应列宽 + 整体居中（表头/内容水平垂直 + 表头灰底22+加粗）；buildVO 补 setLink；新增镜像 `buildCenterAlignmentStrategy` |

前端零改动：`scenic_pilot_admin_web/src/views/activityManage/index.vue` L215-236 直接 fetch 下载后端生成的 Excel blob，列结构由 ActivityExportVO 决定。

### 整体居中实现与表头观感探测结论

`buildCenterAlignmentStrategy()` 构造 `HorizontalCellStyleStrategy` 作为 `ExcelUtils.write` 的第二个 WriteHandler（与 SimpleRowHeightStyleStrategy 并列）：

- **表头样式**：显式声明居中 + 灰底（GREY_25_PERCENT=22, SOLID_FOREGROUND）+ 加粗（不设字号）
- **内容样式**：仅水平 + 垂直居中，其余默认

**探测实证**（临时 ScratchStyleProbeTest A/B 对比，已删）：FastExcel 默认表头本就是 灰底(22)+加粗+fontHeight=14+水平垂直居中；显式声明策略的表头产出与默认**逐字节一致**（WriteFont 只设 bold 不设字号时 fontHeight=14，与默认相同）——表头零观感回归，且不再依赖框架默认样式；内容样式只改对齐无副作用（无填充、不加粗、11pt）。

### 公式注入中和

`neutralizeExcelFormula`：以 `=` `+` `-` `@` 开头的文本前缀单引号 `'`，防止 Excel 打开导出文件时被解释为公式执行（OWASP 口径）。title/link 导出赋值时调用；link 保存时已校验必须 http(s):// 开头，此处为历史数据/纵深防御兜底。

### ⚠️ 链接列宽：@ColumnWidth 对字符串列无效（框架行为结论）

**结论：`ColumnWidthMatchStyleStrategy`（ExcelUtils.write 默认注册的自适应列宽策略）是单调加宽策略，对有字符串内容的列会覆盖 `@ColumnWidth` 注解值——字符串列的 @ColumnWidth 实质无效。**

机制（读源码 + 测试实证）：每列跟踪自身 max（初始 null，表头写入即设表头字节数 ~12）；内容字节数 > 跟踪 max 就 `setColumnWidth` 绝对覆盖。@ColumnWidth 注解在表头单元格 handler 链之后重新应用，所以：

| 场景 | 结果 |
|------|------|
| image 列（@ColumnWidth(14)，byte[] 内容） | byte[] 走 `default: return -1` 跳过加宽 → 保持 14 ✓ |
| link 列（曾试 @ColumnWidth(40)，字符串 30 字节） | 30 > 12 → 覆盖为 30，注解 40 失效（测试实证 expected 10240 but was 7680） |

故 link 字段**不加注解**，走项目标准自适应列宽（与其他导出模块全部字符串列一致），URL 完整显示（上限 255）。图片列因内容非字符串，@ColumnWidth(14) 继续有效。

### 测试验证

`ActivityExportExcelWriteTest` 2/2 通过：

| 验证点 | 断言 |
|--------|------|
| 图片内嵌 | getAllPictures 非空；无图行为空单元格 |
| 图片列宽 | 14*256（@ColumnWidth 生效，列索引 6） |
| 链接列宽 | 30*256（30 字节 URL 自适应，列索引 5） |
| 标题列 | 自适应 > 14*256 |
| 行高 | 表头 25pt / 内容 45pt |
| 整体居中 | 表头/内容水平垂直均 CENTER；表头灰底 22 + 加粗保持 |
| 旧五参签名 | ExcelUtils.write 回归不变 |

### 部署验证

1. 重启后端（Java 改动，target/classes 启动）
2. UI 导出活动列表：「活动链接」列在「活动图片」列前，URL 完整显示
3. 全表居中：表头灰底加粗居中（观感与之前一致），内容水平垂直居中
4. 图片不变形（行高 45pt + letterbox 100×60 不变）

---

## 活动导出失败诊断与分层降级（2026-12）

### 背景（生产事故）

生产导出活动列表 500：下载的 `.xlsx` 打开内容是 `{"code":500,"msg":"系统异常","data":null}`。sit/test 同镜像(v129)、同库导出正常。

**根因链**：生产 Pod 出公网疑似被劫持 → 活动图片 URL 下载返回 `HTTP 200 + HTML 拦截页` → hutool 校验(isOk+大小)放行 → `fitToCell` 对 ImageIO 解析失败的字节**原样返回** → 非图片字节流入 FastExcel/POI 图片类型探测抛异常 → 内存构建阶段失败 → `GlobalExceptionHandler` 兜底(只写业务码不改 HTTP 状态，仍 200) → 前端 `response.ok` 恒 true 把错误 JSON 存成假 xlsx。

### 修复（三层 + 前端一层）

| 层 | 改动 | 说明 |
|---|------|------|
| ① 根因修复 | `OperationInfoServiceImpl.fitToCell` 魔数白名单 | ImageIO 可解析 → letterbox(原逻辑)；不可解析 → 魔数白名单裁决：PNG/JPEG/GIF/BMP/WEBP(POI 5.4 支持集)原样嵌入，**其余(HTML 拦截页等)丢弃留空**，不再无条件原样返回 |
| ② 分层降级 | `OperationInfoController.exportActivity` | 完整导出(带图+样式)失败 → 自动降级裸导出(去图+无样式) + 响应头 `X-Export-Degraded: image`；再失败 → 诊断报告 JSON + HTTP 500 |
| ③ 诊断报告 | 新增 `ActivityExportDiagnoseVO` + `writeExportDiagnose` | 前端脱敏版(stage/elapsedMs/exceptionChain 类名+消息/convertError 行列字段/图片取证/conclusion)+ 日志完整版(堆栈/取证)，日志关键字 `exportActivity-diagnose` |
| ④ 前端 | `activityManage/index.vue handleExport` | content-type 含 json 或 !ok → 解析 JSON 弹错误消息(msg 含结论)，诊断详情打 console，**不再把错误 JSON 存成假 xlsx**；识别 `X-Export-Degraded` 头弹降级提示 |

### 关键设计

- **先构建后写流**：`ExcelUtils` 新增 `writeBytes(sheetName, head, data, handlers)` 重载（现有 `write` 方法零改动，全项目其他导出模块零影响）。Controller 先拿字节再写响应，构建期异常时响应流未被污染，可安全 `response.reset()` 输出诊断 JSON
- **图片取证**：`downloadImage` 记录 httpStatus/contentType/bytesLength/魔数(前 8 字节 hex)；`fillActivityImages` 用 `ConcurrentLinkedQueue` 收集（8 线程并发写，普通 ArrayList 会丢数据）；Service `exportActivity(reqVO, imageDiagnoses)` 签名带收集器（调用方仅 Controller 一处）
- **conclusion 规则库**（`buildConclusion`，按优先级匹配，可追加）：OOM → 堆内存；HikariPool/SQLTransientConnectionException → 连接池耗尽；SQLException → SQLState；ExcelDataConvertException → 第 X 行第 Y 列(字段 Z)；LinkageError → 依赖冲突；200+非 image Content-Type → 出公网劫持；httpStatus=null → 网络不通
- **脱敏口径**：堆栈/JVM/SQL 细节只进日志；前端版含 stage、elapsedMs、exceptionChain(类名+消息)、convertError、图片取证(url/status/魔数/rejectReason)、conclusion
- **降级不静默**：降级成功响应带 `X-Export-Degraded: image` 头，前端弹 warning
- **双层 catch**：诊断报告输出自身异常(响应已提交/断连)只 log 不外逃

### 测试（9/9 通过）

| 测试类 | 用例 | 覆盖 |
|--------|------|------|
| `ActivityExportImageFitTest`(新) | 6 | HTML 拦截页丢弃、webp 魔数放行、垃圾字节丢弃、真 PNG letterbox 回归、魔数白名单各格式、toMagicHex 格式 |
| `ActivityExportExcelWriteTest` | 3(原 2 + 新 1) | 既有写路径回归 + `testWriteBytesDegradedFallback` 降级机制(异常 handler 使完整导出失败 → 裸导出成功) |

命令：`mvn test -pl yudao-module-system -am -Dtest='ActivityExportExcelWriteTest,ActivityExportImageFitTest' -Dsurefire.failIfNoSpecifiedTests=false`

### 部署验证

1. sit 回归：正常导出(带图/样式/居中不变)、模拟坏图(导出成功+图片列留空)
2. prod：导出可用；若仍失败，拿到的 JSON 即诊断报告（stage/conclusion/图片取证直接定位），日志检索 `exportActivity-diagnose` 拿完整堆栈
3. 生产 Pod 内 `curl -s -o /dev/null -w "%{http_code} %{content_type}\n" <活动图片URL>` 可佐证劫持假设（预期 200 image/png；若为 text/html 即坐实）

---

## themeActivity 模块（主题活动）

### 概述

主题活动 = 主题化营销活动，租户固定 125（世界之窗）、scenicType=1，对齐游乐模块（AmusementProgram/Rides）的 controller/service/mapper/DO 结构。与游乐差异：无 isFee 收费/三方状态同步/券票绑定/导入导出，新增 `is_display` H5 展示开关与越南语音频/docx 简介（共 8 种 file_type）。坐标链路接入 `scenic_spot_coordinate_info`（relation_type=6），全局搜索接入 SJZC pointSearch 策略。

### 数据结构

| 表名 | 说明 |
|------|------|
| `theme_activity_basic_info` | 主题活动基础信息（名称、坐标、区域、开关、运营状态、无障碍、点击数等） |
| `theme_activity_file_info` | 文件表（8 种 file_type：图片/视频/中英越音频 + 中英越 docx 简介） |
| `scenic_spot_coordinate_info`（复用） | 坐标配置表，主题活动占用 `relation_type=6`，存 WGS-84 |

### 数据库字段（theme_activity_basic_info）

| 字段 | 类型 | 说明 |
|------|------|------|
| id | BIGINT (seq) | 自增主键 |
| theme_activity_type | INT DEFAULT 1 | 主体类型（1:世界之窗） |
| theme_activity_id | INT | 主题活动业务ID（5 位随机，租户+id 软删唯一索引） |
| theme_activity_name | VARCHAR(255) | 名称（中文存库，H5 走 translateFields 翻译） |
| longitude / latitude | DOUBLE PRECISION | 主表存 GCJ-02（B 端高德用） |
| area_id | INT | 所属区域（字典 `SCENIC_PERFORMANCE_AREA_CONFIG`） |
| start_time / end_time | VARCHAR(32) | 活动起止时间（`yyyy-MM-dd HH:mm:ss` 或 `yyyy-MM-dd`） |
| theme_introduction | TEXT | 主题介绍（中文） |
| operational_status | BOOLEAN | 运营状态（true 运营中 / false 暂停） |
| external_operational_status | VARCHAR(32) | 三方运营状态 normal/suspended/stopped-sale（非沙坡头恒 NULL） |
| waiting_time | INT | 等候时间（分钟） |
| accessible_facilities | TEXT | 无障碍设施（JSON 数组字符串） |
| accessibility_custom | VARCHAR(255) | 无障碍自定义文案 |
| visitor_notice | TEXT | 游客须知 |
| is_nearby_display | SMALLINT | 附近设置展示（0-不展示 1-展示） |
| is_display | SMALLINT DEFAULT 1 | H5 展示开关（0-隐藏 1-展示） |
| is_guide_map | SMALLINT DEFAULT 1 | 导览地图 marker 开关（0-否 1-是） |
| click_number | INT DEFAULT 0 | 前端点击数（H5 详情访问 +1） |
| status | SMALLINT DEFAULT 1 | 总开关（0-禁用 1-正常） |
| tenant_id | BIGINT DEFAULT 0 | 租户（125=世界之窗，继承 TenantBaseDO） |

### 核心功能

| 接口 | 方法 | 路径 | 说明 |
|------|------|------|------|
| 主题活动操作 | POST | `/system/themeActivity/operateThemeActivity` | operationType=add/update/updatedisplay/delete；`hasAnyPermissions('themeActivity:create','themeActivity:update','themeActivity:delete')` |
| 详情查询（B 端回填） | GET | `/system/themeActivity/queryThemeActivityById` | 按 themeActivityId 查，返回 OpRespVO；`themeActivity:query` |
| 分页列表（B 端） | POST | `/system/themeActivity/getThemeActivityBasicInfo` | 不过滤 is_display，运营可见全部；`themeActivity:query` |
| 文件上传 | POST | `/system/themeActivity/fileUpload` | OSS 单文件上传，返回 {name,url}；`themeActivity:create` |
| H5 列表 | POST | `/system/themeActivity/getThemeActivityList` | `@PermitAll @TenantIgnore`，过滤 status=1 AND is_display=1 AND is_guide_map=1 |
| H5 详情 | GET | `/system/themeActivity/getThemeActivityDetail?id=&type=` | `@PermitAll @TenantIgnore`，返回详情并 click_number+1 |

### VO 字段

**ThemeActivityOpReqVO**（add/update/delete 复用）：themeActivityType、themeActivityId、themeActivityName、longitude/latitude、areaId、startTime/endTime、themeIntroduction（@Size 5000）、isDisplay、isGuideMap、operationalStatus、externalOperationalStatus、accessibleFacilities（List）、accessibilityCustom、visitorNotice（@Size 2000）、isNearbyDisplay、imageFileUrl（List<Map> 多图）、videoFileUrl、audioFileChineseUrl/EnglishUrl/VietnameseUrl、introductionFileChineseUrl/EnglishUrl/VietnameseUrl。

**ThemeActivityOpRespVO**：上述字段全量回填 + clickNumber、status。

**ThemeActivityPageReqVO**（继承 PageParam）：themeActivityName（模糊）、themeActivityType、areaId、status、isDisplay、tenantId。

**ThemeActivityAppReqVO**：scenicType（必填）、lat/lng（用户坐标，距离/步行计算）、sortType（2-距离最近；空按 startTime 升序）、pointId（全局搜索定位用）。

**ThemeActivityAppRespVO**：themeActivityId（H5 映射 performanceId）、themeActivityName、lng/lat（String，坐标表 WGS-84 覆盖主表）、areaIdValue、address（坐标表逆地理编码）、startTime/endTime、distance/walkTime、smallThumUrl、themeIntroduction、accessibleFacilities、accessibilityCustom、visitorNotice、isNearbyDisplay、operationalStatus、image（List<String>）、video、audioList（type 1中/2英/3越）、introductionList（docx 预解析纯文本，复用 WordContentCacheDAO）。

### 业务特点

- **三开关语义**：`status` 总开关（禁用后全链路不返回）；`is_display` H5 展示开关（隐藏后 App 列表/地图/全局搜索均不返回，B 端仍可见可改，列表开关列走 `updatedisplay` 轻量更新不动其他字段）；`is_guide_map` 导览地图 marker 开关。H5 列表/详情/PointLoader 三处过滤一致：`status=1 AND is_display=1 AND is_guide_map=1`。
- **坐标双表联动**：主表存 GCJ-02（B 端高德地图用），坐标配置表存 WGS-84（H5 用）。写入经 `ScenicSpotCoordinateService.syncAdd/syncUpdateCoordinate(relationType=6)`，内部 GCJ-02→WGS-84 转换；删除经 `syncDeleteCoordinate`。H5 读侧用坐标表 WGS-84 覆盖主表，沙坡头/直通租户由 `ScenicTenantConstants.isGcj02Passthrough` 守卫跳过覆盖。
- **点位搜索接入**：`ThemeActivityPointLoader.load(tenantId, typeName, result)` 被 SJZC pointSearch 策略调用，过滤条件与 App 列表一致，新景区接入只需在其策略 `loadFromDb` 加一行。
- **关联游乐项目**：对齐 AmusementProgram/Rides 模式（5 位随机业务ID、文件 file_type/sortId、软删 status=0+deleted=1、click_number 累加带租户防跨租户）。
- **WindowTheWorldDataServiceImpl 集成**：主题活动在 H5 列表/附近展示（amusementRidesService.getScenicTypeFirstPart 解析 tenantId）。
- **缓存失效**：add/update/updatedisplay/delete 均标 `@PointSearchCacheEvict` + `@Transactional`，清除 `h5_point_search_index:{tenantId}`。

### 文件结构

```
yudao-module-system/.../themeActivity/
├── controller/
│   ├── admin/themeActivity/
│   │   ├── ThemeActivityController.java
│   │   └── vo/（ThemeActivityOpReqVO / ThemeActivityOpRespVO / ThemeActivityPageReqVO）
│   └── app/themeActivity/
│       ├── ThemeActivityAppController.java
│       └── vo/（ThemeActivityAppReqVO / ThemeActivityAppRespVO）
├── service/
│   ├── themeActivity/
│   │   ├── ThemeActivityService.java
│   │   ├── ThemeActivityAppService.java
│   │   └── impl/ThemeActivityServiceImpl.java
│   └── search/ThemeActivityPointLoader.java
└── dal/
    ├── dataobject/themeActivity/（ThemeActivityBasicInfo / ThemeActivityFileInfo）
    └── mysql/themeActivity/（ThemeActivityBasicInfoMapper / ThemeActivityFileInfoMapper）

yudao-server/.../db/migration/V36__create_theme_activity_tables.sql
sql/theme_menu_and_dict.sql
```

### 注意事项

- **V36 合并历史**：原 V36（建表）+ V37（补字段）+ V38（删 is_fee）+ V39（坐标回填）合并为单脚本——因模块未上生产故合并。坐标回填段用临时函数 `tmp_gcj02_to_wgs84` + `NOT EXISTS` 守卫幂等，仅对存量的 `longitude/latitude` 非 NULL 行写入坐标表（relation_type=6），执行末 `DROP FUNCTION`。生产 Flyway 重复执行为无操作。
- **坐标算法**：V36 内联的 PG 函数与 `CoordinateTransformUtils.gcj02ToWgs84` 一致，`radLat := gcj_lat / 180.0 * PI`（**用原始纬度，不要用 `lat-35`**——后者是早期错误实现）。脚本末刷新 `scenic_spot_coordinate_info.relation_type` 注释补齐 `5=餐饮、6=主题活动`。
- **权限对齐**：`operateThemeActivity` 用 `@PreAuthorize("@ss.hasAnyPermissions('themeActivity:create','themeActivity:update','themeActivity:delete')")` 三权限任一放行；queryById / 分页 / fileUpload 各自独立 `themeActivity:query` / `themeActivity:create`。
- **is_fee 字段删除**：与游乐差异——主题无收费字段，OpReqVO/RespVO/DO/SQL 均不含 isFee。
- **列表返回地址**：B 端分页列表直接返回 `ThemeActivityBasicInfo`（DO），地址由 H5 链路在 App Service 内经 `ScenicSpotCoordinateService.queryCoordinatesByRelationIds(scenicType, 6, ids)` 批量补 address；B 端列表不返地址。
- **所属区域字典**：`area_id` 关联字典 `SCENIC_PERFORMANCE_AREA_CONFIG`，App 端经 `dictDataService.getDictData(PERFORMANCE_AREA_CONFIG, value).getLabel()` 取中文值。
- **菜单/字典 SQL 部署**：`sql/theme_menu_and_dict.sql` 不走 Flyway，需 SIT 手工执行——前置检查 `system_menu id BETWEEN 5200 AND 5209` 与 `system_dict_data dict_type='h5_index_type_config' AND value='1257'` 各返回 0 行；写入 8 条菜单（id 5200-5207）+ 1 条字典（value=1257 主题活动 tab，tenant 125）；执行后需清 Redis 菜单/权限缓存或重启后端 Pod，否则 B 端看不到新菜单。
- **业务ID生成**：`generateUniqueThemeActivityId()` 取 10000-99999 随机数，`selectCount` 命中即重试，与游乐 `generateUnique5DigitId` 同模式。
- **文件全量替换**：update 时先 `softDeleteFileInfos`（status=0 + deleted=true）再 `saveFileInfos`，与游乐重写模式一致；`updateDisplay` 不动文件字段。

---

## operationInfo 模块（运营信息：营业时间/运营活动/法定节假日）

### 概述

operationInfo 模块管理景区运营信息三要素：每日营业时间（day_info）、运营活动（activity）、法定节假日（holiday）。V35 建表 + 注册 Quartz 任务 + 菜单（注释状态）。H5 月聚合接口 `getAppMonthInfo` 按月返回每日 `open_status/open_time/close_time` + 当日活动列表 + 节假日标记，Redis 月缓存（`OperationMonthCacheDAO`）。GraphQL `operationInfo` 查询读同一月缓存。节假日为全局数据（`tenant_id=1`），三张表 DO 均继承 `TenantBaseDO`。

### 数据结构（3 表）

| 表名 | 说明 |
|------|------|
| `system_operation_day_info` | 每日运营信息表（营业时间），唯一键 `(tenant_id, biz_date)` |
| `system_operation_activity` | 运营活动表，索引 `(tenant_id, start_date, end_date)` |
| `system_operation_holiday` | 法定节假日表（holiday-cn 同步，全局 `tenant_id=1`），唯一键 `(tenant_id, holiday_date)` |

### 数据库字段（关键字段）

**system_operation_day_info**

| 字段 | 类型 | 说明 |
|------|------|------|
| id | BIGSERIAL PK | 主键 |
| biz_date | DATE NOT NULL | 运营日期 |
| open_status | SMALLINT NOT NULL DEFAULT 1 | 0-暂停营业 1-正常营业 |
| open_time | VARCHAR(8) | 营业开始时间，如 09:30 |
| close_time | VARCHAR(8) | 营业结束时间，如 21:30 |
| night_entry_time | VARCHAR(8) | 夜场入园时间，如 18:00 |
| tenant_id | BIGINT NOT NULL DEFAULT 1 | 租户ID(景区) |

**system_operation_activity**

| 字段 | 类型 | 说明 |
|------|------|------|
| id | BIGSERIAL PK | 主键 |
| title | VARCHAR(64) NOT NULL | 活动名称 |
| sub_title | VARCHAR(30) | 活动副标题 |
| image | VARCHAR(512) NOT NULL | 活动图片URL |
| link | VARCHAR(512) | 活动链接(https?://) |
| start_date | DATE NOT NULL | 活动开始日期 |
| end_date | DATE NOT NULL | 活动结束日期 |
| immediate | SMALLINT NOT NULL DEFAULT 1 | 是否立即生效：0-否 1-是 |
| status | SMALLINT NOT NULL DEFAULT 0 | 生效状态(后端维护)：0-未生效 1-生效 2-已失效 |
| tenant_id | BIGINT NOT NULL DEFAULT 1 | 租户ID(景区) |

**system_operation_holiday**

| 字段 | 类型 | 说明 |
|------|------|------|
| id | BIGSERIAL PK | 主键 |
| holiday_date | DATE NOT NULL | 节假日/调休日期 |
| name | VARCHAR(32) NOT NULL | 节日名称，如 国庆节 |
| is_off_day | SMALLINT NOT NULL | 1-休(法定假) 0-班(调休上班) |
| year | INT NOT NULL | 所属年份 |
| tenant_id | BIGINT NOT NULL DEFAULT 1 | 租户ID(全局统一为1) |

### 核心功能

**B端接口（OperationInfoController，`/system/operationInfo`，均 `@PreAuthorize`）**

| 接口 | 方法 | 权限 | 说明 |
|------|------|------|------|
| saveDayInfos | POST | system:operation-info:save | 批量保存营业时间（按日期 upsert，DuplicateKey 降级 update） |
| getDayInfosByMonth | GET | system:operation-info:query | 按月查每日运营信息（admin 直查 DB，month YYYY-MM） |
| getMonthCalendar | GET | system:operation-info:query | admin 月历聚合（复用 app 聚合逻辑 + admin 鉴权 + 当前登录租户） |
| saveActivity | POST | system:operation-info:save | 保存活动（id 空=新增/非空=更新） |
| getActivityPage | GET | system:operation-info:query | 活动分页（title 模糊，updateTime 倒序） |
| deleteActivity | DELETE | system:operation-info:delete | 删除活动 |
| exportActivity | GET | system:operation-info:query | 导出 Excel（不分页全量，含链接列/居中/公式中和/图片内嵌） |
| updateActivityImmediate | POST | system:operation-info:save | 切换是否立即生效（重算 status + 清缓存） |
| syncHoliday | POST | system:operation-info:save | 手动同步法定节假日（year，返回 -1=未发布） |

**App 接口（AppOperationInfoController，`/system/operationInfo`，均 `@PermitAll @TenantIgnore`）**

| 接口 | 方法 | 说明 |
|------|------|------|
| getAppMonthInfo | GET | 月聚合运营信息（calendarOverrides/dayHours/dayActivities），由 scenicType 解析租户，走 Redis 月缓存 |
| getAppActivityList | GET | H5 园区活动列表（进行中+未开始，已过期不返回；startDate 升序，进行中在前） |

### VO 字段（关键字段）

**SaveActivityReqVO**（保存活动）：id(空新增), title(@NotBlank max64), image(@NotBlank https), link(@NotBlank `^https?://`), startDate/endDate(@NotNull YYYY-MM-DD), immediate(@NotNull 0/1)

**ActivityRespVO**（活动分页项）：id, title, image, link, startDate, endDate, immediate, status(实时计算), createTime, updateTime

**ActivityExportVO**（导出）：title, startDate, endDate, immediateText(是/否), statusText(未生效/生效中/已失效), link, image(byte[], @ColumnWidth(14)), createTime

**MonthOperationInfoReqVO**：month(@NotBlank YYYY-MM), scenicType(@NotNull)

**MonthOperationInfoRespVO**：calendarOverrides(Map<YYYY-MM-DD, DayOverrideVO>), dayHours(Map<date, DayHoursVO>), dayActivities(Map<date, List<AppActivityVO>>)

**DayOverrideVO**：mark(rest/work/paused, null=无), hasActivity(Boolean)

**DayHoursVO**：openTime(如 "09:30 - 21:30", null=未公布), nightEntryTime

**AppActivityVO**：id, title, dateRange(如 "9月25日–11月22日"), description(=subTitle), image, link

### Redis 缓存（OperationMonthCacheDAO）

| 项 | 说明 |
|----|------|
| 月聚合 Key | `h5_operation_month:{tenantId}:{month}` |
| 节假日 Key | `h5_operation_holiday:1:{month}`（全局，租户位固定占位 1） |
| 月聚合 TTL | `H5CacheUtils.calculateListExpire()`（约 1800±300s 防雪崩） |
| 节假日 TTL | 86400s（24h） |
| 空值防穿透 | `NULL_PLACEHOLDER`，月聚合 5min，节假日 120s |
| 降级 | Redis 异常 → `getAppMonthInfo` 降级直查 DB（仅日志，不抛 500） |

**evict 时机**

| 触发 | 失效范围 |
|------|---------|
| `saveDayInfos` | 跨月逐月 `evictMonth(tenantId, month)`（按 dates 提取月份去重） |
| `saveActivity`/`deleteActivity`/`updateActivityImmediate` | `evictMonthByTenant(tenantId)`（整租户全月 pattern + 500ms 延迟双删） |
| `HolidaySyncService.syncYear` | `evictAllMonth()`（`h5_operation_month:*`）+ `graphQlListCacheDAO.evictAllTenants(H5_GRAPHQL_OPERATION_INFO)` |
| 所有写操作 | 同时 `evictGraphqlCacheAfterCommit(tenantId, null)`（事务提交后清 `h5_graphql_operation_info`） |

### 业务特点

- **月聚合**：`buildMonthInfo` 查 day_info + activity(区间交集 `selectOverlapByRange`) + holiday(二级缓存) 三表；节假日→`rest/work`，暂停营业(`open_status=0`)→`paused`，`immediate=1` 的活动按区间逐日填充 `hasActivity` + `dayActivities`
- **按天预告**：未开始即上日历（不要求今天已生效），已结束(`status==EXPIRED`)不上日历；`immediate!=1` 跳过日历填充
- **状态实时计算**：`calcActivityStatus(immediate, startDate, endDate)` → 0未生效/1生效/2已失效；`ActivityRespVO`、导出 `statusText` 均实时算，非持久化
- **月历惰性校正**：`buildMonthInfo` 检测 `a.status != 实时status` 时静默 `updateById(new DO().setId().setStatus())`（new DO 审计字段全 null，updateFill 正常填充，**该路径本就正确，勿动**）
- **节假日同步**：`holiday-cn`(NateScarlet/holiday-cn GitHub raw) 经 jsDelivr CDN 主备域名拉取，OkHttp 连接/读取 10s 超时；`@PostConstruct ensureCurrentAndNextYear` 启动兜底当年+次年；`syncYear` 返回 -1 表示数据源空（次年未发布）；upsert 单条；全局 `tenant_id=1`
- **update_time 修复**：`saveActivity`/`updateActivityImmediate` 均「`selectById` 查实体 → 改字段 → `entity.clean()` → `updateById`」。根因：`selectById` 带出旧 `updateTime`(非 null)，MyBatis-Plus `DefaultDBFieldHandler.updateFill` 只在字段为 null 时填充，旧值原样写回；`BaseDO.clean()` 清空四审计字段后 updateFill 重填
- **导出 Excel 增强**：含 `link` 列（位于 `statusText` 与 `image` 之间）；第二个 WriteHandler `buildCenterAlignmentStrategy`（表头灰底+加粗+居中、内容水平垂直居中）；`neutralizeExcelFormula` 对以 `= + - @` 开头的 title/link 前缀单引号防公式注入；图片并行下载 letterbox 到 100×60 白底 PNG 内嵌

### Quartz 任务（OperationHolidaySyncJob）

| 项 | 说明 |
|----|------|
| Bean 名称 | `operationHolidaySyncJob` |
| 实现 | `implements JobHandler`，`@TenantIgnore`，`execute` 调 `holidaySyncService.syncYear(now.year+1)` |
| V35 SQL 注册 | `id=nextval('public.infra_job_seq')`，name='法定节假日同步'，status=1，cron=`'0 0 3 * 11,12 ?'`，`ON CONFLICT (id) DO NOTHING` |
| Cron 含义 | 每年 11-12 月每天 03:00 尝试同步次年（国务院通常 10-11 月发布，发布后自动捕获） |
| 部署提醒 | Flyway 执行后 **Quartz 不会自动注册**，需手动调 `POST /admin-api/infra/job/sync` 注册到 `qrtz_*`，再 trigger 验证 |

### 文件结构

```
yudao-module-system/.../
├── controller/
│   ├── admin/operationInfo/{OperationInfoController.java, vo/}
│   └── app/operationInfo/{AppOperationInfoController.java, vo/}
├── service/operationInfo/
│   ├── OperationInfoService.java
│   ├── HolidaySyncService.java
│   └── impl/{OperationInfoServiceImpl.java, HolidaySyncServiceImpl.java}
├── dal/
│   ├── dataobject/operationInfo/{OperationActivityDO, OperationDayInfoDO, OperationHolidayDO}
│   ├── mysql/operationInfo/{OperationActivityMapper, OperationDayInfoMapper, OperationHolidayMapper}
│   └── redis/operationInfo/OperationMonthCacheDAO.java
└── job/OperationHolidaySyncJob.java

yudao-server/.../db/migration/V35__operation_info.sql
```

### 注意事项

1. **V35 菜单注释**：第 5 节菜单注册以注释状态存在，`parent_id` 需替换为目标环境「运营时间管理」目录的实际菜单 ID，部署时人工确认后执行，执行后需刷新菜单缓存/重新登录生效。
2. **infra_job 需手动 sync**：V35 用 `nextval('public.infra_job_seq')` 注册（用序列安全）。但 Flyway 插入 `infra_job` 后 Quartz 不会自动注册到 `qrtz_*`，部署后必须 `POST /admin-api/infra/job/sync`，前提 `application-local.yaml` 中 `QuartzAutoConfiguration` 排除行已注释（Quartz 已启用）。
3. **update_time 修复细节**：`updateById` 前 `entity.clean()` 清四审计字段，updateFill 重填 `updateTime`/`updater`；`createTime`/`creator` 为 null 不进 SET 子句。月历惰性校正路径本就正确，勿动。updater 字段 JSON 转义脏污属 `JsonbStringTypeHandler` 全局问题，单独立项处理。
4. **状态字段非持久化口径**：B 端活动 `status` 列虽持久化但展示口径为实时计算；月聚合惰性校正只在校正时写库，列表/详情/导出均不读持久化 status。
5. **节假日全局性**：`OperationHolidayDO` 继承 `TenantBaseDO`（统一字段），但数据全局 `tenant_id=1`；`HolidaySyncServiceImpl` 标 `@TenantIgnore` 手动写 `tenantId=1`；缓存 key 租户位固定占位 `1`。
6. **Javadoc 与 SQL 冲突**：`OperationHolidaySyncJob` Javadoc 的 cron `0 0 3 1 11 ?`/`id=43` 与 V35 SQL 的 `0 0 3 * 11,12 ?`/`nextval` 不符，以 V35 SQL 为权威。

---

## cateringProgram 模块（餐饮管理 B端）+ cateringRides 模块（餐饮 H5）

### 概述

餐饮模块分 B 端管理（cateringProgram）与 H5 查询（cateringRides）两部分，整体镜像 `amusementProgram` / `amusementRides`：basic/detail/file 三主表 + goods 菜品表，B 端 CRUD + 导出、H5 列表/详情，接入坐标配置表（relation_type=5）、pointSearch（tab 1255）、GraphQL（`caterings` 查询）。V26 初始化表/字典/菜单/角色授权，V28/V32/V33 增量补字段与菜品表。

### 数据结构（4 表）

| 表名 | 说明 | 迁移 |
|------|------|------|
| `catering_program_basic_info` | 基础信息（名称、坐标、区域、介绍、电话、点击/评论数、运营状态） | V26 |
| `catering_program_detail_info` | 详情（开放时间、多时间段 JSON、无障碍设施、游客须知、等待时间、附近展示） | V26 + V28 |
| `catering_program_file_info` | 附件（图片/视频/语音/讲解词/简介文件，file_type+sort_id） | V26 |
| `catering_goods` | 菜品展示（tenant_id+catering_id+name+image_url+sort，覆盖式保存） | V33 |

三主表 DO 均继承 `TenantBaseDO` + `@TenantIgnore`（B 端跨租户可见，查询走手动 tenant 过滤）；`CateringGoodsDO` 继承 `TenantBaseDO` 但**无** `@TenantIgnore`（租户表，由拦截器自动注入 tenant_id）。

### 数据库字段（basic_info / detail_info / goods 关键字段）

**basic_info**：`catering_type`(1=世界之窗)、`catering_id`(业务ID,部分唯一索引 tenant_id+catering_id WHERE deleted=0)、`catering_name`、`longitude/latitude`(Double)、`area_id`、`is_guide_map`、`catering_introduction`、`catering_phone`(V32,varchar20,非必填)、`click_number`/`reviews_number`、`status`、`operational_status`(bool DEFAULT true)、`tenant_id`。

**detail_info**：`opening_start_time`/`opening_end_time`(varchar100)、`opening_time_slots`(V28,varchar500,JSON串)、`accessible_facilities`(varchar500,JSON数组串)、`accessibility_custom`(varchar3000)、`visitor_notice`(text)、`is_nearby_display`、`waiting_time`(DO 标 `FieldStrategy.ALWAYS`,update 总写)、`status`。

**goods**：`tenant_id`、`catering_id`(bigint)、`name`(varchar255)、`image_url`(varchar1024)、`sort`(int)、`deleted`。索引 `idx_catering_goods_biz(tenant_id, catering_id)`。

### 核心功能（B端接口表 + H5 接口表分开）

**B 端**（`CateringProgramController`，`/system/cateringProgram`）：

| 接口 | 方法 | 说明 |
|------|------|------|
| `/operateCateringProgram?operationType=add/update/delete` | POST | 新增/修改/删除（单接口分流） |
| `/queryCateringProgramById?cateringId=` | GET | 查询详情 |
| `/getCateringProgramBasicInfo` | POST | 分页列表 |
| `/fileUpload` | POST | OSS 上传（`cateringRide:create`） |
| `/exportCateringProgramDetailInfo` | POST | 导出 ZIP（Excel + 图片/视频/音频） |

**H5**（`CateringRidesController`，`/system/cateringRides`，`@PermitAll @TenantIgnore`）：

| 接口 | 方法 | 说明 |
|------|------|------|
| `/getCateringRidesList` | POST | 列表（分页+排序+距离+步行时间+券标记） |
| `/getCateringRidesDetail?id=&type=` | GET | 详情（含菜品 goodsList） |

### VO 字段

**CateringProgramOpReqVO**：cateringType, cateringId, cateringName, cateringPhone(@Size 20), longitude, latitude, areaId, isGuideMap, cateringIntroduction, openingStartTime, openingEndTime, openingTimeSlots(List<Map>), accessibleFacilities(List), accessibilityCustom, visitorNotice(@Size 2000), isNearbyDisplay, waitingTime, imageFileUrl(List<Map>), videoFileUrl(Map), audioFileChineseUrl/EnglishUrl(Map), operationalStatus, couponList(List<PromoRelationItemVO>), goodsList(List<CateringGoodsItemVO>)。

**CateringRidesReqVO**（继承 PageParam）：sortType(1推荐/2离我最近/3等待时间/4开放时间最近,默认1), sortOrder(1正/2倒,默认1), lat(默认22.53170), lng(默认113.94047), scenicType(默认1), operationalStatus, pointId。

**CateringRidesRespVO**：cateringId, cateringName, waitingTime, lat/lng(String), address, distance, walkTime, smallThumUrl, areaId, areaIdValue, operationalStatus, openingStartTime, openingEndTime, openingTimeSlots(List<Map>), hasCoupon。

**CateringRidesDetailRespVO**：cateringId, cateringName, cateringPhone, openingStartTime, openingEndTime, openingTimeSlots, waitingTime, areaId, areaIdValue, isGuideMap, cateringIntroduction, accessibleFacilities(List), accessibilityCustom, visitorNotice, isNearbyDisplay, image(List<String>), video, audioList(List<AudioList{audio,type}>), operationalStatus, lat/lng(Double), address, goodsList(List<CateringGoodsItemVO>)。

### 业务特点

- **镜像 amusement_program 结构**：basic/detail/file 三表 + 三 Mapper + `operateCateringProgram` 单接口分流；5 位随机业务 ID（`generateUnique5DigitId`）；名称唯一校验；坐标同步走 `ScenicSpotCoordinateService` relation_type=5。
- **多时间段 JSON**：`opening_time_slots` varchar(500) 存 JSON 串如 `[{"start":"09:00","end":"11:30"}]`，DO 字段 String；H5 列表 sortType=4 取 slots 最早开始/最晚结束作为生效时间窗分段排序。
- **菜品覆盖式保存**：`CateringGoodsService.saveGoods` 先 `delete(tenantId+cateringId)` 再逐条 insert，`@Transactional(REQUIRED)`；`null=不动，空数组=清空`；上限 MAX_GOODS=10。
- **pointSearch 接入**：`SJZCPointSearchStrategy.loadCaterings`（typeName="餐饮"，tab 1255）查 `catering_program_basic_info`(tenantId, isGuideMap=1, status=1)；B 端增删改标 `@PointSearchCacheEvict`。
- **GraphQL 接入**：`caterings(scenicType, lang)` 经 `GraphqlQueryServiceImpl` 委托 `cateringRidesService.getCateringRidesList(pageSize=-1 全量)` → `CateringGraphqlRespVO`；缓存前缀 `h5_graphql_catering`（TTL 1800s）。
- **V26 菜单授权**：顶级目录"餐饮管理" + 页面 + 5 按钮（permission 前缀 `cateringRide`）；角色授权 `tenant_admin`/`管理员` @ tenant_id=125；字典 `h5_index_type_config` value=1255 label="餐饮"。
- **券绑定**：`PromoService.BIZ_TYPE_CATERING`，H5 列表分页后 `enrichCouponBadge` 批量查 `getValidCouponCountMap` 回填 `hasCoupon`。
- **数据安全**：update 路径 `basicInfo.clean()`/`detailInfo.clean()` 防审计字段回写；删除前校验演出节目关联（`listReferencingPerformanceNamesByRelationId(5, cateringId)`）。

### 文件结构

```
yudao-module-system/.../
├── controller/admin/cateringProgram/{CateringProgramController.java, vo/}
├── controller/app/cateringRides/{CateringRidesController.java, vo/}
├── service/cateringProgram/
│   ├── CateringProgramService.java
│   ├── CateringGoodsService.java          # 具体 @Service（非 interface+impl）
│   └── impl/CateringProgramServiceImpl.java
├── service/cateringRides/{CateringRidesService.java, impl/CateringRidesServiceImpl.java}
└── dal/
    ├── dataobject/cateringProgram/{BasicInfo, DetailInfo, FileInfo, CateringGoodsDO}
    └── mysql/cateringProgram/{BasicInfoMapper, DetailInfoMapper, FileInfoMapper, CateringGoodsMapper}
```

### 注意事项

- **V26 角色授权仅 tenant 125**：菜单/角色授权/租户套餐写入硬编码 `tenant_id=125`，其他景区需手动补授权；幂等守卫以 `permission='cateringRide:query'` 存在即整体跳过。
- **opening_time_slots 仅世界之窗使用**：V28 注释与字段说明均标注"仅世界之窗使用"；其他景区沿用单段时间。
- **goods 覆盖式保存语义**：`saveGoods` 物理删除旧记录后重插，非增量；前端需传全量列表。`catering_goods` 为租户表（无 @TenantIgnore），写入/查询必须同租户——B 端详情回显与删除级联均取 `basicInfo.getTenantId()`（记录所属租户）。
- **删除级联**：basic 置 status=0/deleted=1、detail 置 status=0、file 置 status=0（均软删）+ 清 promo_relation + 物理删 catering_goods + `syncDeleteCoordinate(5, cateringId)`。
- **H5 接口 @TenantIgnore + 手动 tenant 过滤**：与 pointSearch 同口径，手动 `eq(tenantId, Long.valueOf(scenicTypeFirstPart))`。

---

## shopManage 模块（商店管理 B端）+ shopManageApp 模块（商店 H5）+ shopGoods（购物设施商品）

### 概述

商店管理（shopManage）独立建表，与购物设施（shoppingFacility）/自营商店完全分离，自成一套 B 端 CRUD + H5 列表/详情 + 商品展示配置 + 优惠券绑定的完整链路。三子模块分工：shopManage（B端 CRUD）、shopManageApp（H5 列表/详情/商品）、shopGoods（购物设施商品 service，与 shopManage 的 ShopManageGoods 是两套完全隔离的表与 Service）。

### 数据结构

| 表名 | 来源脚本 | 所属模块 | shop_id 引用 | 说明 |
|------|---------|---------|-------------|------|
| `shop_manage_info` | V30 | shopManage | 本表主键 `shop_id`（5位随机） | 商店基础信息（含 `is_fee`） |
| `shop_manage_detail` | V30 | shopManage | `shop_manage_info.shop_id` | 开放时间/无障碍/游客须知/附近展示 |
| `shop_manage_file` | V30 | shopManage | `shop_manage_info.shop_id` | 图片/视频/音频附件 |
| `shop_manage_goods` | V31 | shopManage | `shop_manage_info.shop_id` | 商店商品展示配置（覆盖式保存） |
| `shop_goods` | V29 | shoppingFacility（shopGoods service） | `shopping_facility_basic_info.shopping_id` | 购物设施商品展示配置（覆盖式保存） |

> `shop_goods`（V29）与 `shop_manage_goods`（V31）字段结构几乎一致，但 **shop_id 指向不同的父表**，是两套完全隔离的商品展示配置。

### 数据库字段

**shop_manage_info（V30）**：`id`(SERIAL)、`shop_id`(INT)、`shop_name`(VARCHAR1000)、`scenic_type`(INT,默认1)、`longitude/latitude`(NUMERIC10,7)、`area_id`(INT,可空)、`is_guide_map`(INT,默认0)、`is_fee`(INT,默认0)、`shop_introduction`(TEXT)、`click_number/reviews_number`(INT,默认0)、`operational_status`(BOOL,默认TRUE)、`status`(INT,默认1)、`tenant_id`(BIGINT)。唯一索引 `uk_shop_manage_info_shop_id WHERE deleted = 0`。

**shop_manage_goods（V31）**：`shop_id`(BIGINT)、`name`(VARCHAR255)、`image_url`(VARCHAR1024)、`sort`(INT)、`deleted`(INT,0/1)。

**shop_goods（V29）**：字段同 shop_manage_goods；V29 同时给 `shopping_facility_basic_info` 加 `is_fee`(INT,默认0,CHECK 0/1)。

### 核心功能（B端 + H5 接口表）

**B端 `/system/shopManage`**（`ShopManageController`，`@PreAuthorize` 权限 `shop:manage:*`）：

| 接口 | 方法 | 说明 |
|------|------|------|
| `/operate?operationType=add\|update\|delete` | POST | 商店增/改/删（单接口分发，`@LogRecord` 操作日志） |
| `/queryById?shopId=` | GET | 商店详情（含券绑定 + 商品展示回显） |
| `/getList` | POST | 分页列表（按 tenantId/shopId/areaId/shopName/isFee 筛选） |
| `/fileUpload` | POST | OSS 文件上传 |
| `/export` | POST | 导出 ZIP（每店一个 Excel + 图片/视频/音频文件） |

**H5 `/system/shopManageApp`**（`ShopManageAppController`，`controller/app/shopManage/`，`@PermitAll + @TenantIgnore`）：

| 接口 | 方法 | 说明 |
|------|------|------|
| `/getShopManageAppList` | POST | 商店列表（全量查→内存排序→内存分页，`pageSize=-1` 返回全量供地图 marker） |
| `/getShopManageAppDetail?id=&type=` | GET | 商店详情（坐标表 WGS-84 覆盖，租户校验防跨租户） |
| `/getShopGoodsList?id=&type=` | GET | 商店商品展示（按 IP 限流 10/s） |

### VO 字段

**ShopManageOpReqVO**：shopId、shopName、scenicType、longitude/latitude、areaId、isGuideMap、isFee、shopIntroduction、openingStartTime/openingEndTime、accessibleFacilities(List)、accessibilityCustom、visitorNotice(`@Size(max=2000)`)、isNearbyDisplay、imageFileUrl(List<Map>)、videoFileUrl/audioFileChineseUrl/audioFileEnglishUrl(Map)、operationalStatus、couponList(`List<PromoRelationItemVO>`)、goodsList(`List<ShopGoodsItemVO>`)。couponList/goodsList 约定：null=不处理，空数组=清空。

**ShopManageAppReqVO**（继承 PageParam）：scenicType(默认1)、type(默认1,派生租户)、lat/lng、sortType(1编号/2距离/4开放时间)、sortOrder(1升/2降)、pointId(精确过滤)。

**ShopManageAppDetailRespVO**：含 couponList(`List<PromoCouponRespVO>`)、accessibleFacilities、accessibilityCustom、visitorNotice、isNearbyDisplay、imageFileUrl/videoFileUrl/audioFileChineseUrl/audioFileEnglishUrl。

### 业务特点

- **独立建表与购物设施隔离**：shopManage 四张表（V30/V31）与 `shopping_facility_*` / `shop_goods`(V29) 完全分离；商店 5 位随机 shopId（10000–99999，查重 100 次）。
- **is_fee**：`shop_manage_info.is_fee`（V30）与 `shopping_facility_basic_info.is_fee`（V29）是两套独立字段。
- **商品覆盖式保存**：`ShopManageGoodsService.saveGoods` 与 `ShopGoodsServiceImpl.saveGoods` 均「先 delete 旧行 → 按表单顺序 insert 新行」；上限 10 个商品（`MAX_GOODS=10`）。
- **nearby 接入（dataType=6）**：`getDataNearWorldWindow` 查 `shop_manage_info`(status=1/deleted=0)，坐标表 `relationType=3` 覆盖经纬度 + address，`respVO.setDataType(6)`、`dataId=shopId`。
- **pointSearch 接入（tab 1256）**：`SJZCPointSearchStrategy.loadShopManages`（`TYPE_SHOP_MANAGE="商店"`，过滤 `isGuideMap=1 + status=1 + tenantId`）。
- **GraphQL 接入**：`shops(scenicType, lang)` 查询；缓存 key `H5_GRAPHQL_SHOP`，B 端增删改后 `evictGraphqlCacheAfterCommit`。
- **操作日志**：`addShop/updateShop/deleteShop` 均 `@LogRecord`。
- **坐标同步**：relationType=3，新增/更新调 `syncAdd/syncUpdateCoordinate`（GCJ-02→WGS-84），删除调 `syncDeleteCoordinate`；删除前校验坐标是否被演出节目关联，已关联则禁止删除。
- **优惠券绑定**：`PromoService.BIZ_TYPE_SHOP=2`，新增/更新同事务覆盖式重写关系，删除级联清理；H5 列表富化 `hasCoupon` 标记。
- **GCJ-02 直通**：`ScenicTenantConstants.isGcj02Passthrough(tenantId)` 为真时（如沙坡头130）H5 不用坐标表 WGS-84 覆盖。

### 文件结构

```
yudao-module-system/.../
├── controller/admin/shopManage/{ShopManageController.java, vo/}
├── controller/app/shopManage/{ShopManageAppController.java, vo/}    # app 包，非 admin
├── service/shopManage/
│   ├── ShopManageService.java
│   ├── ShopManageGoodsService.java          # 具体 @Service 类（无 interface/impl 拆分）
│   └── impl/ShopManageServiceImpl.java
├── service/shopManageApp/{ShopManageAppService.java, impl/ShopManageAppServiceImpl.java}
├── service/shopGoods/{ShopGoodsService.java, impl/ShopGoodsServiceImpl.java}    # 购物设施商品（独立）
├── dal/dataobject/shopManage/{ShopManageInfoDO, DetailDO, FileDO, GoodsDO}
├── dal/dataobject/shopGoods/ShopGoodsDO.java
├── dal/mysql/shopManage/{InfoMapper, DetailMapper, FileMapper, GoodsMapper}
├── dal/mysql/shopGoods/ShopGoodsMapper.java
└── resources/graphql/shop/shop.graphqls
```

### 注意事项

1. **shop_goods vs shop_manage_goods**：字段结构几乎相同，但 `shop_goods`(V29) 的 `shop_id` 指向 `shopping_facility_basic_info.shopping_id`（购物设施），由 `ShopGoodsService` 管理；`shop_manage_goods`(V31) 的 `shop_id` 指向 `shop_manage_info.shop_id`（商店管理），由 `ShopManageGoodsService` 管理。**完全隔离，不可混用**。
2. **V29/V30/V31 关系**：V29 属购物设施模块改造（加 is_fee + 建 shop_goods 表）；V30/V31 属商店管理模块新建。
3. **`ShopManageAppController` 实际路径**：`controller/app/shopManage/`（H5 控制器在 app 包下），非 admin 包。
4. **`ShopManageGoodsService` 无 interface/impl 拆分**：为单一具体 `@Service` 类。
5. **shopManageApp H5 列表不分页查 DB**：全量查询后内存排序 + 内存分页（`pageSize=-1` 返回全量供地图 marker）。
6. **删除前演出节目关联校验**：商店坐标（relationType=3）若被演出节目 `performanceLocationIds` 引用，`deleteShop` 抛 400 提示先解除关联。

---

## promo 模块（优惠券/购票套餐绑定）

### 概述

游乐项目/商店/餐饮与第三方「优惠券/购票套餐」的绑定关系管理。仅运营配置（绑定关系 + 跳转链接 + 排序）落 PostgreSQL，第三方券模板/票务商品明细存 Redis 不落库，由 `PromoGateway` 调三方网关拉取。Admin 端提供券模板/票套餐分页查询与绑定关系回显，App(H5) 端按游乐项目聚合关系(DB)+明细(Redis)返回。绑定关系随游乐项目主表单一次提交，本模块 Admin 控制器只提供查询。

### 数据结构

- 表 `promo_relation`（V27 迁移），DO `PromoRelationDO` 继承 `TenantBaseDO`，`@KeySequence("promo_relation_seq")`
- 第三方明细不落库，缓存于 Redis（`PromoCacheDAO`）

### 数据库字段

| 字段 | 类型 | 说明 |
|------|------|------|
| id | BIGSERIAL | 主键 |
| tenant_id | BIGINT NOT NULL | 租户ID |
| biz_type | SMALLINT NOT NULL | 业务类型：1-游乐项目、2-商店、3-餐饮 |
| biz_id | BIGINT NOT NULL | 业务ID（游乐项目 amusementId / 商店 shoppingId） |
| item_type | SMALLINT NOT NULL | 明细类型：1-优惠券、2-购票套餐 |
| item_id | VARCHAR(64) NOT NULL | 第三方券模板ID / 票务商品ID |
| item_name | VARCHAR(255) | 名称快照（三方明细缺失时兜底展示） |
| jump_url | VARCHAR(512) | 跳转链接，可空 |
| sort | INTEGER NOT NULL DEFAULT 0 | 排序值（拖拽结果） |

索引：`uk_promo_relation_item` UNIQUE (tenant_id, biz_type, biz_id, item_type, item_id) WHERE deleted=0（条件唯一，覆盖式重写须置旧行 deleted=1）；`idx_promo_relation_biz` (tenant_id, biz_type, biz_id)。

### 核心功能（Admin+App 接口表）

**Admin（`/system/promo`，PromoAdminController）**，统一 `@PreAuthorize` 校验 amusement/shopping/catering 多权限：

| 接口 | 方法 | 说明 |
|------|------|------|
| `/couponTemplate/page` | GET | 优惠券模板分页（读穿缓存 / `force` 强制刷新；keyword/code/type 内存过滤分页） |
| `/ticket_package/page` | GET | 购票套餐分页（接口未定，先 stub） |
| `/relation/list` | GET | 绑定关系回显（scenicType/bizType/bizId） |

**App/H5（`/system/promo`，PromoAppController，`@TenantIgnore`）**：

| 接口 | 方法 | 说明 |
|------|------|------|
| `/getList` | GET | 获取游乐项目券/票列表（`@PermitAll` + `@RateLimiter(10/s, ClientIp)`） |

**Service 关键方法**：
- `validateRelations`：上限校验（优惠券 ≤10、购票套餐 ≤20）
- `saveRelationsInCurrentTx`（`REQUIRED`，与主表单共用事务）：覆盖式重写（旧行 deleted=1 再插入）
- `removeRelations`：逻辑删除（业务删除级联清理）
- `getPromoItems`：H5 关系(DB)+明细(Redis)组装，明细缺失跳过并 warn
- `getValidCouponCountMap`：批量券标计数，与 `getPromoItems` 同源取三方模板列表校验存在性（模板被三方删除/下架不计券标）

### 业务特点

- **运营配置落库 + 三方明细存 Redis**：DB 只存绑定关系+跳转链接+排序；券模板/票商品明细由 `PromoGateway` 拉取缓存于 Redis，不落库
- **PromoGateway**（`PromoGatewayUtils`）：OkHttp POST `application/x-www-form-urlencoded`，签名 `MD5(secret + 非空参数按 key 自然序拼 key+value + secret).toUpperCase()`；HTTP 恒 200，code 字符串 `"10000"` 为成功
- **配置（`yudao.promo`）**：`enabled` 总开关（false 时全链路返回空）、`timeout-ms`(10000)、`page-size`(200)、`max-pages`(20,熔断)、`scenics` 按景区配置（scenicType/baseUrl/appId/secret/parkCode/merchantInfoId，凭证走环境变量）
- **PromoCacheDAO**：继承 `BaseH5CacheDAO`，Redisson 锁防击穿；Key `h5_promo_coupon_list:{tenantId}` / `h5_promo_ticket_list:{tenantId}`；TTL 30 分钟；`force` 强制刷新返回空时保留旧值不覆盖；回源失败吞错降级空列表
- **覆盖式重写**：绑定关系保存先逻辑删除旧行（deleted=1）再插入新行，避免撞条件唯一索引
- **券标口径对齐**：`getValidCouponCountMap` 与 `getPromoItems` 同源取三方模板列表，仅统计 itemId 仍存在于三方模板中的绑定行

### 文件结构

```
yudao-module-system/.../
├── config/promo/PromoGatewayProperties.java
├── controller/{admin/promo, app/promo}/
├── dal/
│   ├── dataobject/promo/PromoRelationDO.java
│   ├── mysql/promo/PromoRelationMapper.java
│   └── redis/h5/promo/PromoCacheDAO.java
├── service/promo/
│   ├── PromoService.java
│   ├── PromoRelationQueryService.java    # 独立批量查询 Service，避免双向依赖
│   └── impl/{PromoServiceImpl, PromoRelationQueryServiceImpl}
└── util/promo/PromoGatewayUtils.java
```

### 注意事项

- H5 接口 `@TenantIgnore`，Mapper 方法显式传 tenantId，不依赖租户上下文
- 票套餐三方接口未确认，`queryAllTicketPackages` 当前短路返回空 list，联调时移除短路恢复分页拉取
- 绑定关系保存随游乐项目主表单一次提交（`saveRelationsInCurrentTx` 共用事务），Admin 控制器只提供查询
- 同一批提交按（截断后的）itemId 去重，避免撞部分唯一索引

---

## shortcode 模块（短码跳转）

### 概述

全局短码 → 目标 URL 的 302 跳转服务。B 端管理短码 CRUD，公开接口 `/app-api/s/{code}` 302 重定向到 targetUrl。PostgreSQL 权威存储 + Redis 无 TTL 读缓存 + 空值占位防穿透 + 启动预热。全局表（无 tenant_id），DO 继承 `BaseDO` 而非 `TenantBaseDO`，是项目多租户隔离的唯一例外。

### 数据结构

- 表 `short_code`（V25 迁移），DO `ShortCodeDO` 继承 `BaseDO`（全局表，无 tenant_id），`@KeySequence("short_code_seq")`
- 状态常量：`STATUS_ENABLED=1`、`STATUS_DISABLED=0`（注意与框架 `CommonStatusEnum` 0=开启 语义相反）

### 数据库字段

| 字段 | 类型 | 说明 |
|------|------|------|
| id | BIGSERIAL | 主键 |
| code | VARCHAR(16) NOT NULL | 短码（字母数字下划线连字符，唯一） |
| target | VARCHAR(2048) NOT NULL | 跳转目标 URL（http/https） |
| remark | VARCHAR(255) | 备注 |
| status | SMALLINT NOT NULL DEFAULT 1 | 状态：1-启用、0-禁用 |
| create_time / update_time | TIMESTAMP | 创建/更新时间 |
| deleted | INT NOT NULL DEFAULT 0 | 逻辑删除 |

索引：`uk_short_code_code` UNIQUE (code) WHERE deleted=0（条件唯一，逻辑删除后可重建同 code）；`idx_short_code_status` (status, deleted)。

> 无 `expire` 字段：短码无过期概念，停用靠 `status=0`。

### 核心功能

**B 端管理（`/system/short-code`，ShortCodeController）**：

| 接口 | 方法 | 权限 | 说明 |
|------|------|------|------|
| `/page` | POST | system:short-code:query | 分页查询（code/remark 模糊、status 精确） |
| `/get` | GET | system:short-code:query | 获取详情 |
| `/create` | POST | system:short-code:create | 创建短码（先落库再刷缓存） |
| `/update` | POST | system:short-code:update | 编辑短码（code 不可修改） |
| `/update-status` | POST | system:short-code:update | 启用/禁用 |
| `/delete` | GET | system:short-code:delete | 逻辑删除（先落库再延迟双删缓存） |

**公开跳转（`/app-api/s/{code}`，ShortCodeRedirectController）**：`@PermitAll` + `@TenantIgnore` + `@ApiAccessLog(enable=false)`。命中 → 302 重定向 target；未命中/停用 → 302 到 `yudao.short-code.redirect-fallback-url`（留空则 404）。

### 业务特点

- **全局表无 tenant**：`short_code` 无 tenant_id，DO 继承 `BaseDO`；application.yaml `tenant.ignore-tables` 显式声明 `short_code`；项目多租户隔离唯一例外
- **302 纯跳转**：不渲染页面、不查租户、不写访问日志
- **Redis 无 TTL 读缓存**：`ShortCodeCacheDAO` 值为纯 URL 字符串（非 JSON，跳转链路性能敏感）；正常值不设过期（靠写操作主动失效），空值占位 300s 防穿透
- **延迟双删**：`deleteWithDelay` 立即删 + 500ms 异步再删，关闭「读旧库值→写库→回填」竞态窗口
- **启动预热**：`ShortCodeWarmupRunner` 监听 `ApplicationReadyEvent`，先 `deleteAll`（KEYS 全清）再全量重写启用短码；失败不阻断启动
- **条件唯一索引**：`WHERE deleted=0`，逻辑删除后可重建同 code
- **code 不可变**：编辑时传入 code 必须与原值一致，否则抛 `SHORT_CODE_CODE_IMMUTABLE`

### 文件结构

```
yudao-module-system/.../
├── controller/
│   ├── admin/shortcode/{ShortCodeController.java, vo/}
│   └── app/shortcode/ShortCodeRedirectController.java
├── dal/
│   ├── dataobject/shortcode/ShortCodeDO.java
│   ├── mysql/shortcode/ShortCodeMapper.java
│   └── redis/shortcode/ShortCodeCacheDAO.java
└── service/shortcode/
    ├── ShortCodeService.java
    ├── ShortCodeWarmupRunner.java
    └── impl/ShortCodeServiceImpl.java
```

### 注意事项

- **迁入 /app-api**：短码跳转与 GraphQL 端点统一迁入 `/app-api` 前缀；`ShortCodeRedirectController` 位于 `controller.app` 包自动获得前缀，实际路径 `/app-api/s/{code}`。`/app-api/s/**` 已加入 `permit-all-urls` 与 `tenant.ignore-urls`。Nginx 需将 `/app-api/` 转发到后端且规则位于前端 SPA 兜底之前，否则跳转请求被 `index.html` 吃掉
- **V25 菜单不自动授权**：V25 创建菜单（目录 + 菜单 + 4 按钮 query/create/update/delete），不自动做角色授权，由管理员在角色管理手动分配；`super_admin` 天然全权限；全局功能不加入租户套餐 `menu_ids`
- **状态语义反转**：`status` 1=启用 / 0=禁用，与框架 `CommonStatusEnum`（0=开启）相反
- **错误码**：`SHORT_CODE_NOT_EXISTS`(1_002_038_000)、`SHORT_CODE_DUPLICATE`(1_002_038_001)、`SHORT_CODE_STATUS_INVALID`(1_002_038_002)、`SHORT_CODE_CODE_IMMUTABLE`(1_002_038_003)
- **配置**：`yudao.short-code.redirect-fallback-url`（未命中/停用兜底页，留空则 404）

---

## 增量修复与配置条目（2026-10~11）

### geocode radLat 修复（坐标系系统性偏东 27 米，2026-11）

**问题**：`CoordinateTransformUtils.gcj02ToWgs84` / `wgs84ToGcj02` 的 `radLat` 误用 `lat - 35`（早期错误实现），导致所有 GCJ-02↔WGS-84 转换系统性偏东约 27 米。影响范围：坐标配置表存储的 WGS-84、B 端查询回显的 GCJ-02、themeActivity V36 坐标回填、所有 H5 距离计算。

**修复**（commit 04cb330c）：改用标准算法 `radLat = lat / 180.0 * PI`，与高德/国测标准公式一致。同时修复景点 B 端回显判别。

**影响**：此前已落库的坐标配置表 WGS-84 记录存在系统性偏移；themeActivity V36 坐标回填脚本用标准算法，新数据正确。历史偏移数据需视业务影响决定是否批量重算（未强制）。后续所有坐标系相关章节描述的标准算法以此为唯一权威实现。

### 演出节目主经纬度推导兜底（2026-10）

commit 0ebd597f：演出节目主经纬度（`performance_program_basic_info.longitude/latitude`）未传（0/null）时，从演出地点（`performanceLocationIds` 首个带坐标记录）推导兜底。多地点改造后前端不再回填主坐标，B 端列表/附近展示由此兜底逻辑保证坐标非空。

### App 字典接口返回 labelEn（多语言 tab，2026-10）

commit aff392c9：App 字典接口（H5 端 `getDictDataListByDictType` 类接口）返回字段新增 `labelEn`，取自 `system_dict_data.remark` 列。支持 H5 多语言 tab 文案（非中文 locale 读 labelEn）。字典维护时在 `remark` 列填英文文案即可。

### userAction 计数不刷 update_time（2026-10）

commit 7b9b01a5：`incrementClickNumber` / `incrementReviewsNumber` 改用 `update(null, wrapper.set(...))` 模式（同「禁用操作不更新updateTime」修复口径），点击/评论计数不再刷新 `update_time`。同时演出节目查询补 `deleted=0`、修景点评价类型错误。

### deleteUploadFile 异常分支补 return（2026-10）

commit bb9df20b：景点/游乐/服务设施/演出节目 4 个控制器的 `deleteUploadFile` 方法异常分支缺 `return`，OSS 删除失败仍返回成功。补 `return` 修复，失败正确抛错。

### 全局导出文件扩展名 .xls → .xlsx（2026-11）

commit 31957def：全局修正导出文件扩展名 `.xls` → `.xlsx`（FastExcel/POI 产出本就是 xlsx 格式，扩展名错配导致 Excel 打开时弹格式警告）。涉及景点/游乐/服务设施/演出节目/观光车路线/观光车车辆/活动管理等所有导出模块。

### k8s Redis 扩容（运维，2026-10）

- commit 0cdb3f9c：测试环境 Redis 内存 limit 扩容 512Mi→4Gi（sit 生效文件 + 根目录模板同步防回滚）
- commit 4fbb4e15：redis-pvc 对齐集群实际 capacity 8Gi
