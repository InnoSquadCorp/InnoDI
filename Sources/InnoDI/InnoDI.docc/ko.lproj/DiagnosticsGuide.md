# 진단 가이드

InnoDI의 매크로와 build-time validator가 emit하는 진단 코드 레퍼런스입니다.

## 개요

InnoDI 매크로가 만드는 모든 error/warning/note는
`InnoDI.<category>.<id>` 형태(예:
`InnoDI.validation.container.dependency-cycle`)의 안정적인 코드를
가집니다. 이 문서는 코드를 카테고리별로 묶고, 각 코드가 언제 발생하는지
설명하고, 복구 경로를 안내합니다. 코드 ID는 grep 가능하도록 만들어졌고,
메시지 텍스트는 ID를 그대로 두면서 릴리스 사이에 다듬어질 수 있습니다.

카테고리 prefix는 진단을 발생시키는 단계를 반영합니다.

- `InnoDI.usage.*` — 매크로가 *어떻게* 부착됐는지에 대한 구조적
  오류 (잘못된 선언 종류, 타입 어노테이션 누락, 충돌하는 attribute).
- `InnoDI.validation.*` — 파싱 이후 validator가 발견하는 의미적
  오류 (factory 누락, 순환, 알 수 없는 의존성, 계층 위반).

## Assisted factory 진단

- `assisted-factory.invalid-declaration`: `@AssistedFactory`는 이름이
  `AssistedFactory`인 비어 있는 non-generic nested struct에 붙여야 합니다.
- `assisted-factory.missing-declaration`: assisted input이 있지만
  source-visible nested factory bridge가 없습니다.
- `assisted-factory.invalid-arguments`: child type이나 literal static·assisted
  key-path 목록이 없거나 형식이 잘못됐습니다.
- `assisted-factory.duplicate-input`: 한 input이 static 목록과 assisted 목록을
  통틀어 두 번 이상 나타납니다.
- `assisted-factory.input-partition-mismatch`: factory 목록이 child 선언과
  비교해 input을 빠뜨리거나, 잘못 분류하거나, 추가했습니다.
- `assisted-factory.access-level-mismatch`: factory의 접근 수준이 child
  container나 child input bridge 중 하나 이상보다 넓습니다.

build plugin은 각 `@SubContainerFactory`를 child container와 대조합니다.

- `assisted-factory.invalid-bindings`: `bindings:`가 `(child:, parent:)`
  key-path tuple의 literal 배열이 아닙니다.
- `assisted-factory.child-has-no-assisted-input`: child에 `@Input(.assisted)`
  member가 없습니다. 고정 child에는 `@SubContainer`를 쓰세요.
- `assisted-factory.duplicate-static-binding`: 일반 child input을 두 번 이상
  binding했습니다.
- `assisted-factory.assisted-input-bound-as-static`: `bindings:`가 assisted
  child input을 캡처합니다. 그 값은 `callAsFunction`에 넘기세요.
- `assisted-factory.unknown-static-input`: binding의 child key path가 일반
  child `@Input`을 가리키지 않습니다.
- `assisted-factory.missing-static-binding`: binding이 없는 일반 child input이
  하나 이상 있습니다.

## Multibinding 진단

- `multibinding.invalid-contributors`: 인자가 canonical `\Self.member` key
  path로 이루어진 literal 배열 하나가 아닙니다.
- `multibinding.empty-contributors`: contributor 목록이 비어 있습니다.
- `multibinding.duplicate-contributor`: 한 contributor가 두 번 이상
  나타납니다.
- `multibinding.collection-type-required`: `@Multibinding`을 붙인 member가
  배열 타입을 사용하지 않습니다.
- `multibinding.unknown-contributor`: key path가 같은 컨테이너의 direct
  managed dependency를 가리키지 않습니다.
- `multibinding.async-contributor`: 동기 collection이 비동기 provider를
  참조합니다.
- `multibinding.type-mismatch`: contributor에 작성된 타입이 collection 원소
  타입과 다릅니다.

## 명시적 collection metadata 진단

- `provide.invalid-collection-metadata`: `collection:`이 닫힌 literal 형태인
  `.ordered([\Self.member])`,
  `.providers([\Self.member])`,
  `.keyed([.init(key: "id", contributor: \Self.member)])`,
  `.keyedProviders(...)` 중 하나가 아닙니다. 매크로는 코드나 factory body를
  평가하지 않으므로 runtime 변수, 외부 factory 호출, qualified entry
  initializer, escape되거나 보간된 key, 계산된 key path는 거부됩니다.
- `provide.duplicate-collection-key`: keyed metadata 계약이 같은 literal key를
  두 번 이상 선언합니다. 중복된 key를 바꾸거나 제거하세요. InnoDI에는
  암묵적인 last-wins 동작이 없습니다.
- `provide.unknown-collection-contributor`: metadata 항목이 같은 컨테이너의
  다른 direct managed provider를 가리키지 않습니다.
- `provide.async-collection-contributor`: 동기 collection metadata가 async
  provider를 참조합니다. 비동기 생성을 동기 group 뒤에 숨기지 말고 명시적인
  async aggregation 경계를 두세요.

## 자주 보이는 복구 패턴

Factory 이름 후보는 hard, Lazy, Provider 연결의 실제 대상 조건을 따릅니다.
유일한 적격 후보가 있어도 클로저 서명·본문의 binding을 깨뜨리지 않는 경우에만
parameter 이름 자동 수정을 제공합니다. 기존 이름이나 새 이름이 본문에 있으면
중첩 scope를 확인하며 parameter와 그 binding을 사용하는 곳을 직접 바꾸도록
안내합니다. 여러 후보 중 하나를 추측하거나 클로저 본문을 임의로 다시 쓰지 않습니다.

사용할 수 없는 hard 참조는 factory parameter 또는 `with:` key path에 표시하며,
provider 선언 위치 note도 유지합니다. 뒤에 선언된 shared 참조는 provider를
앞으로 옮기거나 `initializationOrder: ContainerInitializationOrder.dependency`를
선택해 복구할 수 있습니다. Shared consumer가 transient provider를 hard
dependency로 참조하면 두 정책 모두 scope 오류입니다. Transient가 먼저
선언되어 있어도 마찬가지이며, 선언 순서를 바꿔서는 복구되지 않습니다.
비슷한 이름의 후보도 각각의 scope·순서·effect 제약을 설명하며, scope나
순서를 자동으로 바꾸는 수정은 제공하지 않습니다.

Transient provider에는 transient consumer, 명시적인 수동 wiring, 또는 지원되는
deferred handle을 선택하세요. 다음 독립 실행 예제는 `Provider<Int>`를 저장하고
컨테이너 생성 이후 호출합니다. Shared factory 안에서 handle을 즉시 호출하는
것은 여전히 유효하지 않으며, deferred target은 기존 동기 생성 조건을 만족해야
합니다.

<!-- diagnostic-recovery: Provider-repaired -->
```swift
import InnoDI

struct Consumer {
    let requests: Provider<Int>
    func next() -> Int { requests() }
}

@DIContainer
struct App {
    @Provide(.transient, factory: 1)
    var request: Int
    @Provide(.shared, factory: { (request: Provider<Int>) in Consumer(requests: request) })
    var consumer: Consumer
}

@main enum Check {
    static func main() { precondition(App().consumer.next() == 1) }
}
```
<!-- /diagnostic-recovery -->

대부분의 진단은 메시지 안에 fix를 직접 담고 있습니다. 반복적으로
보게 되는 패턴은 다음과 같습니다.

- **"`@Provide(.shared, …)`, `@Provide(.transient, …)`, 또는 `@Input`을 사용하세요."** —
  선언이 의도한 수명주기와 일치하지 않는 경우입니다.
- **"`Lazy<T>`를 직접 표기하세요."** — deferred wrapper에 대해
  `typealias`를 썼습니다. 매크로는 syntax를 읽기 때문에, alias된 형태는
  silent하게 hard edge가 됩니다.
- **"그래프를 재구성해 순환을 제거하세요."** — `Lazy<T>`와 `Provider<T>`는
  소유권이 아니라 해소를 지연하므로 순환 그래프는 거부됩니다.
- **"사용자 정의 `Overrides` 타입을 제거하세요."** — 컨테이너의 nested
  타입이 합성된 overrides 빌더와 충돌합니다.
- **"root factory 클로저의 이름 있는 파라미터를 사용하세요."** — sibling DI
  edge는 클로저가 아닌 표현식, property initializer, nested 클로저, 임의
  identifier에서 추론하지 않습니다.

## Provide-scope 진단

가장 자주 만나는 코드:

- `provide.single-binding` — `@Provide`는 선언당 하나의 변수만
  지원합니다.
- `provide.duplicate-attribute` — 한 프로퍼티에 `@Provide`가 둘 이상
  붙었습니다. 정확히 하나만 남기세요. InnoDI는 모호한 선언에 peer storage와
  accessor를 생성하지 않습니다.
- `provide.escaped-identifier-unsupported` — direct provider property 또는
  root factory dependency parameter가 backtick으로 감싼 escaped identifier를
  사용합니다. Unescaped identifier로 이름을 바꾸세요. InnoDI 6.0은 unescaped
  spelling만 storage와 lookup identity로 사용하며 peer 생성 전에 실패합니다.
- `provide.named-property-required` — 바인딩에 이름이 있어야 합니다.
- `provide.explicit-type-required` — 바인딩에 타입 어노테이션이 있어야
  합니다.
- `provide.opaque-type-unsupported` — 명시적 property type이
  `some Protocol`입니다. 생성 storage와 override에는 안정적인 타입이 필요하므로
  existential `any Protocol`로 노출하세요.
- `provide.iuo-type-unsupported` — 명시적 property type이 implicitly
  unwrapped optional `T!`입니다. Storage와 sibling wiring의 optionality 계약을
  하나로 만들도록 명시적인 `T` 또는 `T?`로 바꾸세요.
- `provide.unknown-scope` — `@Provide`는 `.shared` 또는 `.transient`만
  받습니다. 외부 값은 `@Input`으로 선언하세요.
- `provide.unknown-initialization` — `initialization:`이 `.eager` 또는
  `.onDemand`가 아닙니다.
- `provide.unknown-effect` — `effect:`가 `.none` 또는 `.sideEffect`가 아닙니다.
  지원되는 literal 분류를 사용하세요. 매크로는 임의 표현식을 평가하거나
  그 표현식으로 분류를 추론하지 않습니다.
- `provide.initialization-invalid-scope` — `.shared`가 아닌 scope에
  `.onDemand`를 사용했습니다.
- `provide.input-invalid-configuration` — `@Input` 멤버는 factory,
  type, async factory, dependency wiring 설정을 가질 수 없습니다.
- `provide.escaping-invalid-scope` — `@Input`이 아닌 scope에서
  `escaping: true`를 사용했습니다. `.shared` / `.transient`에서는 제거하세요.
  Escaping input 저장만 지원되는 용도입니다.
- `provide.escaping-nonfunction-type` — 명백한 nonfunction 또는 optional
  function type 형태에 `@Input(escaping: true)`를 사용했습니다. Alias
  뒤에 숨은 non-optional function type에만 사용하세요. 매크로는 alias를 해석할 수
  없어 identifier/member type을 보수적으로 허용하므로, 실제 alias가 non-optional
  function type이 아니면 Swift 자체 진단이 추가될 수 있습니다.
- `provide.shared-factory-required` — `.shared`는 `factory:`, `type:`,
  또는 property initializer가 필요합니다.
- `provide.transient-factory-required` — `.transient`는 `factory:`,
  `asyncFactory:`, `Type.self`, 또는 property initializer가 필요합니다.
- `provide.factory-conflict` — `factory:`와 `asyncFactory:`가 둘 다
  주어졌습니다.
- `provide.construction-source-conflict` — `factory:`, `asyncFactory:`,
  `Type.self`, property initializer 중 둘 이상을 함께 사용했습니다. 생성
  source는 정확히 하나만 남기세요.
- `provide.with-requires-type-construction` — `with:`를 factory 또는
  property initializer와 함께 사용했습니다. `with:`는 `Type.self` wiring에서만
  사용하고 factory closure의 edge는 이름 있는 파라미터로 선언하세요.
- `provide.async-factory-invalid-scope` — `asyncFactory:`는 `.shared`와
  `.transient`에서 유효하지만 `@Input`에서는 사용할 수 없습니다.
- `provide.async-factory-must-be-async` — 주어진 closure가 `async`가
  아닙니다.
- `provide.factory-must-be-sync` — `factory:`에 `async` closure가
  주어졌습니다. async construction은 `asyncFactory:`로 옮기세요.
- `provide.factory-must-not-throw` — `factory:`에 throwing closure가
  주어졌습니다. 에러를 factory 내부에서 처리하거나 asynchronous throwing
  작업은 `asyncFactory:`로 옮기세요.
- `provide.bool-literal-required` — `@Provide` Bool 옵션 `escaping:`은 literal
  `true` 또는 `false`여야 합니다.
- `provide.invalid-with-dependencies` — `with:`가 정확히 `\Self.member`로
  표기한 canonical direct-member key path만 담은 literal 배열 또는 `[]`가
  아닙니다. 이름이 있는 container, module-qualified, typealias root, nested
  component, optional chaining, subscript, runtime 배열, 계산된 원소는 거부됩니다.
- `provide.requires-direct-container-member` — `@Provide`가 지원되는
  `@DIContainer` struct의 직접적이고 평범한 stored instance `var`가 아닌 곳에
  붙었거나 지원하지 않는 accessor/storage modifier를 사용했습니다. 의존성을
  해당 컨테이너 안으로 옮기고 `let`, computed/observer accessor block, `lazy`,
  `weak`, `unowned`, `static`/`class`, setter-access modifier, property wrapper,
  conditional/unknown attribute를 제거하세요. `@Provide` 외에 source에 직접 쓰는
  property-level attribute는 지원하지 않으며 `@MainActor`도 포함됩니다. Actor
  격리는 `@DIContainerRole(role: ContainerRole.local, mainActor: true)`로 요청하세요. Provider 선언과 accessor에
  InnoDI가 생성한 격리 attribute는 내부 compiler support입니다.
- `provide.conditional-declaration-unsupported` — `@Provide` 선언 전체가
  `#if` 안에 있습니다. 선언은 conditional compilation 밖으로 옮기고 factory나
  주입 구현 내부에서 분기하세요. 이렇게 해야 peer/accessor macro phase가 일부
  provider만 생성하는 것을 막을 수 있습니다.
- `provide.generated-accessor-manual-attachment` — InnoDI 내부 provider
  accessor 매크로(`_InnoDIProvideAccessor`)를 수동으로 붙였습니다. 이를 제거하고
  컨테이너의 직접 멤버에 `@Provide`를 사용하세요. Accessor는 compiler-owned입니다.
  다른 property wrapper와 의도적으로 위조해 조합한 경우 Swift 자체의 structural
  diagnostic도 함께 발생할 수 있으며, 이 compiler 진단은 안정적인 InnoDI 코드와
  함께 나타나는 것이 예상된 동작입니다.
- `provide.duplicate-factory-parameter` — root factory closure에 같은
  effective parameter 이름이 둘 이상 있습니다. 일반 파라미터와 `Lazy<T>`,
  `Provider<T>` 사이의 중복도 포함됩니다. 모든 dependency parameter에 고유한
  이름을 부여하세요. InnoDI는 dependency lookup table이나 peer storage를 만들기
  전에 해당 provider를 거부합니다.
- `provide.unresolved-factory-parameter` — root factory 클로저의 이름 있는
  파라미터가 컨테이너 멤버나 `with:` key path와 매칭되지 않습니다.
- `provide.unavailable-dependency-reference` — factory parameter 또는 `with:`
  key path가 선택한 초기화 정책이나 construction scope에서 사용할 수 없는
  멤버를 참조합니다. 메시지는 실제 target의 제약을 구분합니다. 뒤에 선언된
  shared provider는 앞에 옮기거나 dependency 정책을 선택하세요. Shared
  consumer의 hard transient dependency는 두 정책과 앞/뒤 선언 순서 모두에서
  사용할 수 없습니다. 이 scope 오류에는 transient consumer 또는 지원되는
  deferred/수동 wiring을 사용하세요.
- `provide.async-dependency-requires-async-consumer` — 동기 factory가 async
  provider를 명시적 sibling edge로 소비합니다. Consumer를 `asyncFactory:`로
  옮기세요. 이 검증은 `validateDAG: false`에서도 동작합니다.
- `provide.throwing-dependency-requires-throwing-consumer` — nonthrowing
  factory가 `async throws` provider를 소비합니다. Consumer의
  `asyncFactory:` 클로저를 `async throws`로 만드세요. 이 검증은
  `validateDAG: false`에서도 동작합니다.
- `provide.with-dependency-requires-synchronous-provider` — `Type.self` +
  `with:`가 async 또는 async-throwing provider를 가리킵니다. Swift key path는
  동기 프로퍼티만 지원하므로 consumer를 이름 있는 파라미터를 가진
  `asyncFactory:`로 다시 작성하세요.
- `provide.unresolved-with-dependency` — `with:` key path가 컨테이너
  멤버를 가리키지 않습니다.
- `provide.lazy-unsupported-target` — `Lazy<T>`가 `asyncFactory:`로
  생성되는 멤버를 가리킵니다. lazy resolver는 동기 방식입니다.
- `provide.lazy-eager-call` — `Lazy<T>`가 `.shared` construction 시점에
  호출되어 soft edge가 다시 eager edge가 됐습니다.
- `provide.provider-non-transient-target` — `Provider<T>`가 `.shared`
  또는 `@Input` 멤버로 해소됐습니다. provider는 `.transient` target이 필요합니다.
- `provide.provider-unsupported-target` — `Provider<T>`가 async transient
  멤버를 가리킵니다. provider handle은 동기 방식입니다.
- `provide.provider-eager-call` — `Provider<T>`가 construction 시점에
  호출되어 그 의도가 무력화됐습니다. 두 eager-call 검사는 factory body만
  읽습니다. factory가 만드는 값의 initializer처럼, factory가 handle을 넘긴
  코드가 construction 중에 그 handle을 호출하면 컴파일은 되지만 런타임에
  `InnoDI: '<member>' was resolved through a Lazy or Provider handle while its container was still initializing`
  메시지로 trap합니다. handle을 저장해 두고 컨테이너 initializer가 반환된 뒤에만
  호출하세요.
- `provide.lazy-aliased` / `provide.provider-aliased` — `Lazy<T>` /
  `Provider<T>`에 대한 `typealias`를 썼습니다. 직접 표기로 다시
  쓰세요. 매크로는 자신이 확장되는 소스만 보고, 실제 compiler는 붙은 선언만
  넘기므로 unit test 밖에서는 file scope 별칭에 이 경고가 나오지 않습니다.
- `deferred-alias.workspace-finding` (build plugin, warning) — file scope,
  타입 member, extension member의 `typealias`가 `Lazy<T>`나 `Provider<T>`를
  직접, 괄호를 통해, 또는 그런 별칭을 거쳐 다시 이름 붙입니다. InnoDI는 별칭을
  해석하지 않으므로 그 별칭으로 적은 factory 파라미터는 hard edge가 됩니다.
  factory 파라미터에 wrapper를 직접 쓰세요.
- `provide.deferred-wrapper-alias-unsupported` (build plugin) — factory
  파라미터가 `Deferred<Service>`처럼 `Lazy`나 `Provider`의 generic 별칭으로
  적혀 있습니다. `InnoDI.Lazy<T>`나 `InnoDI.Provider<T>`로 쓰세요.
- `provide.deferred-wrapper-qualification-required` (build plugin) — factory
  파라미터가 `Lazy<T>`나 `Provider<T>`로 적혀 있는데 같은 모듈이 그 이름의
  타입을 선언해, 그 이름이 InnoDI의 wrapper를 가리키지 않습니다.
  `InnoDI.Lazy<T>`나 `InnoDI.Provider<T>`로 쓰세요. 다른 모듈에 있는 같은
  이름의 타입으로는 발생하지 않습니다.
- `transient-factory.unnamed-parameters` — transient factory closure가
  shorthand나 와일드카드 파라미터를 썼습니다. InnoDI가 주입할 수 있도록
  파라미터에 이름을 붙이세요.

## 컨테이너 단위 진단

- `container.unsupported-declaration-kind` — `@DIContainer`가 class, actor,
  enum, protocol, extension 등 struct가 아닌 선언에 직접 붙었습니다.
  경계를 비제네릭 struct로 옮기고 런타임 상태는 `@Input` 멤버로
  주입하세요.
- `container.private-access-unsupported` — 컨테이너가 명시적으로 `private`라서
  sibling container가 생성된 mount surface에 접근할 수 없습니다. 같은 파일에서
  mount하려면 `fileprivate`를 사용하거나, private namespace 안에 default-access
  container를 중첩하세요.
- `container.generic-unsupported` — 컨테이너가 generic parameter를
  선언했거나 generic nominal 선언 안에 중첩됐습니다. 타입별 동작은
  주입되는 의존성 뒤로 옮기세요.
- `container.unverifiable-enclosing-context` — 컨테이너가 extension 안에
  선언되어 syntax-only 매크로가 확장 대상 타입의 generic 여부를 증명할
  수 없습니다. 선언을 file scope 또는 비제네릭 nominal 안으로 옮기세요.
- `container.local-declaration-unsupported` — 컨테이너가 함수, closure,
  initializer, accessor, switch case, local block 같은 실행 스코프 안에
  선언됐습니다. file scope 또는 비제네릭 nominal 선언 안으로 옮기세요.
  generic 함수 안에 타입을 중첩하거나 local container에 component/root role 같은
  attached-extension macro를 함께 적용하는 등 Swift 언어 자체가 허용하지
  않는 위치에서는 Swift compiler 진단이 함께 나올 수 있습니다.
  현재 Swift toolchain은 computed-property body 안 타입의 attached macro
  context에서 accessor ancestry를 누락합니다. 이 형태는 build-validation
  plugin과 graph CLI의 full-source preflight가 같은 진단으로 차단합니다.
  full-source preflight가 없으면 accessor-local component에서 Swift 또는
  함께 적용한 companion macro의 추가 진단이 발생할 수 있습니다.
- `container.multiple-container-macros` — 한 선언에 컨테이너 매크로가 둘
  이상 붙었습니다. `@DIContainer`와 `@DIContainerRole`을 함께 썼거나 같은
  매크로를 두 번 썼습니다. 컨테이너에는 정확히 하나만 씁니다. 일반 컨테이너는
  `@DIContainer`, component·root·main actor 격리는
  `@DIContainerRole(role: ...)` 하나만 남기고 모든 인자를 그 attribute로
  옮기세요. 두 번째 컨테이너 attribute가 오류를 보고하고 어느 attribute도
  코드를 생성하지 않으므로 재선언 오류가 이어지지 않습니다. fix-it은 의미가
  바뀔 수 없을 때만 attribute를 제거합니다. 똑같이 반복된 attribute이거나,
  다른 컨테이너 attribute 옆의 인자 없는 `@DIContainer`인 경우입니다.
  build-validation plugin과 graph CLI의 full-source preflight도 같은
  attribute에서 같은 오류를 fix-it 없이 보고합니다.
- `container.unknown-dependency` — 참조된 이름이 어떤 컨테이너
  멤버에도 매핑되지 않습니다.
- `container.dependency-cycle` — `Lazy<T>` / `Provider<T>` 간선을 포함한
  소유권 순환이 감지됐습니다. 그래프를 재구성하세요. 이 안전 검사는
  `validateDAG: false`로도 비활성화되지 않습니다.
- `container.custom-init-unsupported` — `@DIContainer`는 이미
  initializer를 합성합니다. 사용자가 작성한 것을 제거하세요. annotation body의
  initializer는 macro가 진단합니다. compiler-plugin macro 입력에는 sibling extension이
  없으므로, 같은 파일 또는 다른 파일 extension의 initializer는 필수
  `InnoDIDAGValidationPlugin` full-source pass가 진단합니다.
- `container.unmanaged-stored-property` — stored instance member에 `@Provide`와
  `@SubContainer`가 모두 없습니다. 빈 컨테이너까지 전체 initializer를 InnoDI 6.0이
  소유하므로 annotation을 추가하거나 computed/static property로 바꾸세요.
- `container.overrides-name-conflict` — 사용자의 nested `Overrides`
  타입이 필수 합성 빌더와 충돌합니다. InnoDI 6.0에서는 오류로 처리하므로
  사용자 선언의 이름을 바꾸세요. 진단 전용 recovery initializer가 mount된
  child container에서 무관한 Swift argument 오류가 연쇄되는 것을 막습니다.
- `container.owned-name-conflict` — `generateOwned: true`가 생성할
  `makeOwned(...)` 또는 `makeOwnedWithOverrides(...)`와 같은 이름의 직접 선언이 있습니다. 사용자 선언의 이름을
  바꾸거나 owned opt-in을 제거하세요.
- `container.owned-unsupported` — 현재 owned prototype은 async transient provider,
  assisted input/factory, collection provider, transient
  child, feature-root helper, custom global actor, member별 actor 격리는 지원하지 않습니다.
  동기 transient와 조건에 맞는 동기 Lazy/Provider edge는 지원합니다.
  Non-Sendable deferred capture의 경계는 <doc:OwnedContainers>를 참고하세요.
  또는 `generateOwned: true`를 제거해 기존 컨테이너 API를 유지하세요.
- `container.owned-requires-dag` — owned lifecycle graph의 모든 의존성을
  검증하려면 `validateDAG: true`가 필요합니다.
- `container.prewarm-name-conflict` — on-demand 컨테이너에 `prewarm`이라는
  direct value 또는 function이 이미 있습니다. 생성되는 선택적 prewarm API가
  모호하지 않도록 이름을 바꾸세요.
- `container.close-async-providers-name-conflict` — 비동기 on-demand
  provider가 있는 컨테이너에 `closeAsyncProviders`라는 direct value 또는
  function이 이미 있습니다. 생성되는 close API가 모호하지 않도록 이름을
  바꾸세요.
- `container.missing-effect-overrides-name-conflict` — effect가 표시된
  provider가 있는 컨테이너는 `Overrides` 빌더가 `DIOverrideEffectValidating`을
  준수하고, 그 `missingEffectOverrides` 요구 사항은 이름을 바꿀 수 없습니다.
  그런데 provider, child, 또는 child의 `<name>Overrides` 슬롯도
  `missingEffectOverrides`라는 이름을 갖게 됩니다(`missingEffect`라는 child가
  그 슬롯을 차지합니다). member 이름을 바꾸세요. `requiredEffectOverrides`,
  `missing`, `set`, `useDefault`라는 provider는 영향을 받지 않습니다.
- `container.mainactor-conflict` — main-actor `@DIContainerRole`이 container
  또는 dependency member의 다른 global actor와 충돌합니다. custom actor를
  제거하거나 `mainActor` 생성을 비활성화하세요. `mainActor:` 없이 custom global
  actor를 붙인 컨테이너 타입은 그 actor의 격리를 유지합니다. <doc:DIContainer>를
  참고하세요. InnoDI는 attribute 이름이 `Actor`로 끝나는 경우에만 custom global
  actor로 인식합니다. `@Session`처럼 다른 이름이면 InnoDI 진단 없이 Swift가 생성된
  async `withOverrides` overload에서
  `global actor 'Session'-isolated initializer 'init(...)' cannot be called from outside of the actor`를
  보고합니다. `typealias SessionActor = Session`처럼 `Actor`로 끝나는 typealias로
  표기하거나 actor 이름을 바꾸세요.
- `container.mainactor-nonisolated-member` — `@Provide` 또는 `@SubContainer`
  member가 `nonisolated`로 격리를 해제해 container의 `mainActor: true`
  계약과 충돌합니다.
- `container.role-token-required` — `@DIContainerRole role:`이
  `ContainerRole.local`, `ContainerRole.component`, `ContainerRole.root` 중
  하나가 아닙니다. 문자열 literal이나 변수 대신 named token을 사용하세요.
- `container.initialization-order-token-required` — `initializationOrder:`가
  `ContainerInitializationOrder.declaration` 또는
  `ContainerInitializationOrder.dependency` named token이 아니거나 같은
  인자가 두 번 이상 나왔습니다. `InnoDI` qualification은 허용됩니다.
  문자열 literal, 축약 member, 별칭, 계산식 대신 named token 하나를 쓰세요.
- `container.bool-literal-required` — `root:`, `validateDAG:`,
  `mainActor:`, `generateOwned:`가 literal `true` 또는 `false`가 아닙니다. build
  configuration별 attribute 분기는 conditional compilation을 쓰세요.
- `container.duplicate-member-name` — `@Provide`/`@SubContainer` 조합을
  포함해 직접 선언된 managed instance member 둘이 같은 property 이름을
  사용합니다. 한 property의 이름을 바꾸세요. InnoDI는 뒤쪽 선언을 진단하고
  첫 선언 위치를 note로 표시하며 모호한 identity의 support를 억제합니다.
- `container.generated-symbol-collision` — 서로 다른 managed property
  이름이 같은 hidden storage, override 또는 child-builder symbol로
  매핑됩니다. `@Provide`나 `@SubContainer` property 하나의 이름을 바꾸세요.
  InnoDI는 source-order first-claim-wins 진단을 사용하고 모든 managed
  accessor를 recovery로 전환해 Swift의 invalid redeclaration과 잘못된
  storage type 연쇄 오류를 막습니다.
- `container.reserved-name-prefix` — direct container declaration이 매크로가
  generated storage와 support용으로 예약한 prefix (`_storage_`, `_override_`,
  `_innoDI`, `_InnoDI`)로 시작합니다. Plain variable, function, nested nominal
  type, typealias, top-level `#if` 안의 선언도 포함합니다. 선언 이름을 변경하세요.
  타입 기반 prewarm의 선택 이름 `_InnoDIPrewarmProvider`도 이 기존 compiler-owned
  namespace를 사용합니다. 일반 payload 타입 이름 `PrewarmProvider`는 예약하지
  않습니다.
- `container.reserved-module-name` — container 자체, enclosing nominal,
  `InnoDI`라는 direct declaration, 또는 `Swift`나 `_Concurrency`라는 direct
  nested type/typealias가 generated support의 module qualifier를 가립니다.
  선언 이름을 변경하세요. 값 namespace의 `Swift`, `_Concurrency` 멤버는 계속
  사용할 수 있습니다. Target-scoped full-source preflight는 같은 진단을 sibling
  file, enclosing member, matching extension, import한 dependency target에서
  보이는 선언까지 확장합니다.
- `generated-qualifier.inheritance-unverifiable` — generated site인 class 또는
  generated site를 lexical scope로 감싸는 class의 첫 inherited type을
  target-scoped source index가 하나로 해소할 수 없습니다. 첫 inherited 위치에는
  superclass가 올 수 있으므로 validator는 container 또는 bridge support를
  생성하기 전에 source-visible class와 typealias chain을 따라갑니다. 이 위치의
  source-visible protocol은 superclass scan을 끝내지만 SDK·binary에만 있거나,
  해소되지 않거나, 모호한 declaration은 fail closed합니다. Generated site를
  struct/enum 또는 source-visible adapter로 옮기거나 inheritance chain을 indexed
  source로 제공하세요. 이 validator는 외부 module을 type-check하지 않는 보수적인
  syntactic index입니다. Class bridge에서는 상속된 type member `Swift`와
  `SwiftUI`가 해당 reserved-module 진단을 받지만 상속된 `InnoDISwiftUI`는
  안전합니다. 다만 직접 또는 lexical scope에서 보이는 같은 이름의 declaration은
  계속 예약됩니다.

## SubContainer 진단

- `sub.single-binding`, `sub.named-property-required`,
  `sub.explicit-type-required` — `@Provide`와 같은 구조적 규칙.
- `sub.scope-required` — `@SubContainer`는 명시적
  `scope: .shared` 또는 `.transient`가 필요합니다.
- `sub.escaped-identifier-unsupported` — `@SubContainer` property가
  backtick으로 감싼 escaped identifier를 사용합니다. Child storage, override,
  SwiftUI helper identity가 canonical하도록 unescaped identifier로 바꾸세요.
- `sub.requires-direct-container-member` — `@SubContainer`가 지원되는
  `@DIContainer` struct의 직접적이고 평범한 stored instance `var`가 아닙니다.
  해당 컨테이너로 옮기고 accessor, storage modifier, wrapper, unknown
  attribute를 제거하세요.
- `sub.conditional-declaration-unsupported` — child 선언 전체가 `#if`
  안에 있습니다. Storage, accessor, parent init 매크로 단계가 일부만
  확장하지 않도록 conditional compilation 밖으로 옮기세요.
- `sub.duplicate-attribute` — 한 property에 `@SubContainer`가 두 번 이상
  선언됐습니다. Child-container attribute를 하나만 남기세요.
- `sub.generated-accessor-manual-attachment` — InnoDI의 숨은
  `_InnoDISubContainerAccessor`를 수동으로 붙였습니다. 제거하세요. 이 compiler
  support는 parent container가 소유합니다.
- `sub.unknown-scope` — `scope:` 값이 `.shared`나 `.transient`가
  아닙니다.
- `sub.conflicts-with-provide` — 한 프로퍼티에 두 attribute를 동시에
  달 수 없습니다.
- `sub.overrides-name-conflict` — 생성된 child override 헬퍼 storage가
  기존 parent 멤버 이름과 충돌합니다.
- `sub.unknown-parent-member` — `with:` key path가 parent 컨테이너
  멤버에 매핑되지 않습니다.
- `sub.unknown-child-input` — `bindings:` child key path가 child
  input에 매핑되지 않습니다.
- `sub.binding-order` — 유효한 child input이지만 `bindings:` tuple 순서가
  child의 source `@Input` 선언 순서와 다릅니다. 보고된 child key path부터
  tuple을 다시 정렬하세요. Swift의 labeled argument는 선언 순서를 따라야 합니다.
- `sub.bindings-conflicts-with-with` — 같은 `@SubContainer`에
  `bindings:`와 `with:`가 함께 나타났습니다 (wiring 형태는 상호
  배타적).
- `sub.invalid-same-name-wiring` — `with:`가 매크로가 읽을 수 있는
  literal key-path 배열이 아닙니다 (런타임 변수와 계산된 원소는 거부).
- `sub.invalid-bindings` — `bindings:`가 literal `(child:parent:)`
  key-path tuple 배열이 아니거나, `parent:` key path에 컴포넌트가 둘 이상 있습니다.
- `sub.noncanonical-parent-key-path` — `with:` 또는 `bindings:`의 `parent:`
  쪽 key path가 `\AppContainer.config` 같은 이름 있는 루트를 씁니다. InnoDI는
  멤버 이름만 읽으므로 루트는 검사된 적이 없습니다. fix-it이 `\Self.config`로
  바꾸며, `InnoDI-Migrate`도 같은 재작성을 적용합니다.
  `@SubContainerFactory(bindings:)`에도 같은 규칙이 적용됩니다.
- `sub.auto-wiring-ambiguous` — parent에 여러 `@Provide` 후보가 있어
  implicit same-name wiring을 추론할 수 없습니다. 명시적 `with:` /
  `bindings:`를 추가하거나, child가 parent input을 받지 않는 경우
  `with: []`을 쓰세요.
- `sub.duplicate-child-binding` — 같은 child input이 두 번 바인딩됐습니다.
- `sub.shared-parent-must-not-be-transient` — `.shared`
  sub-container는 `.transient` parent를 읽을 수 없습니다.
- `sub.async-parent-member` — sub-container input이 비동기 parent member에
  연결됐습니다. child input은 두 child scope 모두에서 동기 값입니다. 동기
  parent member를 연결하거나, parent member를 await한 뒤 child를 직접
  생성하세요. `@SubContainerFactory(bindings:)`도 같은 코드로 보고합니다.
  이때는 그 child input을 `@Input(.assisted)`로 바꾸고 await한 값을 factory에
  전달하세요.

격리되지 않은 부모가 actor에 격리된 child를 mount하는 경우에는 InnoDI code가
없습니다. `@SubContainer`가 child 선언을 볼 수 없기 때문입니다. Swift가 부모의
생성 코드에서
`call to main actor-isolated initializer 'init(...)' in a synchronous nonisolated context`
또는
`call to global actor '<Name>'-isolated initializer 'init(...)' in a synchronous nonisolated context`를
보고합니다. `.transient` main actor child는 대신
`converting non-Sendable function value to '@MainActor @Sendable (inout Child.Overrides) -> Void' may introduce data races`를
보고할 수 있습니다. 부모를 child의 actor로 격리하거나, 그 actor에서 만든 child를
`@Input`으로 받으세요. <doc:DIContainer>를 참고하세요.

## 그래프 단위 진단 (build plugin)

- `graph.dependency-cycle` — 글로벌 DAG (component-role 그래프 전반)에서
  cycle이 감지됐습니다.
- `graph.ambiguous-container-reference` — 한 이름이 여러 컨테이너에
  매칭됐습니다.
- `graph.unresolved-container-reference` — 컨테이너 참조가 분석한 어떤
  컨테이너로도 해석되지 않습니다. `--root`에는 module 이름이 없으며,
  <doc:Validation>의 컨테이너 간 edge 절에 적힌 경우에만 첫 구성 요소를
  module로 읽습니다. 네이티브 Xcode project에서는 build plugin이 빌드하는
  target의 source만 보므로, 다른 target이나 Swift package에 선언한 컨테이너도
  이 코드를 냅니다. 대처 방법은 <doc:IntegrationGuide>의 빌드 플러그인 절에
  있습니다.
- `graph.excluded-container-reference` — 컨테이너 참조가 semantic resolver가
  지원하지 않는 형태입니다. 해당 줄에 이유가 표시됩니다.
- `graph.duplicate-semantic-identity` — 조건 없는 두 선언이 하나의 컨테이너
  identity를 공유합니다. 서로 다른 파일의 file-private 동명 선언과 Xcode plugin
  Tuist fallback의 서로 다른 module에 있는 동명 선언은 충돌하지 않습니다.
  <doc:Validation>을 참고하세요.
- `graph.conditional-identity-unresolved` — 한 컨테이너 identity의 선언들이
  분석이 평가할 수 없는 `#if` 분기를 통해서만 충돌합니다.
- `graph.root-pruning-no-roots` — `--root-pruning roots`를 요청했지만
  `@DIContainerRole(role: ContainerRole.root)`를 선언한 컨테이너가 없습니다.
- `workspace.skipped-source-link` (`--root`를 받은 build coordinator, warning) —
  root 아래의 Swift source link가 root 밖으로 이어지거나 대상이 없어서 그 실행이
  검증하지 않았습니다. graph CLI는 같은 link를 stderr에 출력합니다. link를
  복구하거나 지우거나, 대상을 소유한 package를 검증하세요.

## SwiftUI 진단

- `swiftui.feature-root-duplicate-default` — `@SubContainer`에 default
  feature root가 두 개 이상 선언됐습니다.
- `swiftui.feature-root-helper-name-conflict` — 생성된 헬퍼 이름이
  기존 멤버와 충돌합니다.
- `swiftui.feature-root-invalid-alias` — feature-root alias 인자가
  유효한 Swift identifier로 파싱되지 않습니다.
- `swiftui.feature-root-hosting-requires-bool` — `FeatureRoot(..., hosted:)`에는
  literal `true` 또는 `false`가 필요합니다. `true`이면 컨테이너 파일에서 SwiftUI와
  InnoDISwiftUI를 import하세요.
- `swiftui.feature-root-invalid-root` — `featureRoot:` 또는 `featureRoots:`
  항목이 `RootView.self` 같은 root view 타입 표현식을 사용하지 않았습니다.
- `swiftui.environment-bridge-unknown-member` — `@DIEnvironmentBridge`
  key path가 컨테이너 멤버로 해소되지 않습니다.
- `swiftui.environment-bridge-duplicate-member` — 같은 key path가
  두 번 나열됐습니다.
- `swiftui.environment-bridge-duplicate-environment` (warning) — 두 매핑이
  같은 `EnvironmentValues` key path를 설정합니다. 생성 modifier는 매핑을 순서대로
  적용하므로 bridge 아래 뷰는 첫 멤버를 읽고 뒤 매핑은 효과가 없습니다. 두 매핑 중
  하나를 제거하세요.
- `swiftui.environment-bridge-async-member` — `asyncFactory` 기반의
  컨테이너 멤버가 `EnvironmentValues`로 매핑됐습니다. synchronous
  값을 노출하거나, 내부에서 async 작업을 수행하는 service를
  주입하세요.
- `swiftui.environment-bridge-invalid-keypath` — `environment:`가
  `EnvironmentValues` 또는 `SwiftUI.EnvironmentValues`를 root로 하는 하나의
  direct-property key-path literal이 아닙니다. 생성 코드에서 lexical capture
  없이 key path를 보존하기 위해 alias, 다른 root, chain, subscript를 거부합니다.
- `swiftui.environment-bridge-invalid-arguments` — bridge 매크로가
  지원되는 key-path 리스트 형태 외의 인자를 받았거나, 매핑 tuple에 `member` 또는
  `environment` 요소가 없습니다. `("service", \EnvironmentValues.service)` 같은
  레이블 없는 tuple은 매크로 파라미터의 tuple 타입처럼 위치로 읽습니다.
- `swiftui.environment-bridge-reserved-module-name` — bridge 대상이나 이를
  감싸는 nominal·generic parameter, 또는 target의 direct nested
  type/typealias에 있는 `Swift`/`SwiftUI`/`InnoDISwiftUI` 이름이 생성 modifier의
  module qualifier를 가립니다. 타입 선언이나 generic parameter 이름을
  바꾸세요. 같은 이름의 값 멤버는 계속 사용할 수 있습니다. 필수
  target-scoped full-source preflight는 attached macro가 검사할 수 없는 sibling
  file, enclosing member, matching extension, import한 dependency target에서
  보이는 선언까지 같은 진단으로 차단합니다.
- `swiftui.environment-bridge-generated-name-conflict` — bridge target이 생성
  멤버를 다시 선언했습니다. `_InnoDIEnvironmentBridgeModifier`는 direct nested
  nominal type, protocol, typealias, static/class variable·function, enum
  case와 충돌하고,
  `_innoDIEnvironmentBridgeModifier`는 direct instance variable 또는 parameter가
  없는 instance function과만 충돌합니다. Top-level `#if` branch는 재귀적으로
  검사합니다. 대문자 이름의 instance value/function, 소문자 이름의 static/class
  member와 parameter가 있는 overload, target·generic parameter 이름, 반대
  namespace의 선언, nested body 안의 선언은 계속 사용할 수 있습니다.
- `swiftui.environment-bridge-extension-context-unsupported` — bridge 대상이
  extension이거나 extension 안에 중첩되어 있습니다. Attached syntax macro는
  생성 전 다른 파일의 extension-member lookup을 검증할 수 없으므로 file 또는
  nominal scope로 옮기세요. Target-scoped full-source preflight는 source compile
  전에 두 형태에 모두 이 진단을 내며, 필수 plugin을 연결하지 않으면 direct
  extension attachment를 Swift가 먼저 거부할 수 있습니다.
- `swiftui.environment-bridge-local-declaration-unsupported` — bridge 대상이
  function, initializer, deinitializer, subscript, accessor 또는 closure 안에
  선언되어 있습니다. 생성 conformance가 안정적인 lookup path를 갖도록 file
  또는 nominal scope로 옮기세요. Attached macro가 Swift의 local-declaration
  진단보다 먼저 이 경계를 안정적으로 소유할 수 없으므로 build/CLI
  full-source pass가 내는 진단입니다.
- `swiftui.environment-bridge-unsupported-declaration-kind` — bridge 대상이
  actor, protocol 또는 다른 지원하지 않는 선언 종류입니다. Struct, class,
  enum으로 옮기세요.
- `swiftui.environment-bridge-private-nested-target` — 생성 conformance path에
  다른 타입 안에 중첩된 `private` target 또는 enclosing nominal이 있습니다.
  해당 private lookup component를 `fileprivate` 또는 default access로 바꾸세요.
  File-scope private target은 계속 지원하며 생성 protocol witness는
  `fileprivate`로 넓어집니다.
- `swiftui.environment-bridge-parameter-pack-unsupported` — bridge target이
  generic parameter pack을 선언합니다. 일반 generic parameter를 사용하거나
  bridge를 non-generic adapter type으로 옮기세요. InnoDI 6.0은 Swift의
  variadic-generics runtime에서 trap 가능한 modifier 생성을 fail closed합니다.

## Component / Hierarchy 진단

- `component.escaped-target-unsupported` — component-role 대상이 backtick으로
  감싼 escaped identifier를 사용합니다. 생성되는 `<Container>Dependencies`
  peer가 하나의 canonical Swift 이름을 갖도록 타입을 unescaped identifier로
  바꾸세요. 이 진단은 peer macro만 소유하며 member와 extension role은 진단
  사본이나 잘못된 support 선언을 만들지 않고 fail closed합니다.
- `component.requires-container` — legacy `@DIComponent`는 지원되는
  component `@DIContainerRole` 타입으로 이주해야 합니다.
- `component.overrides-builder-required` — component role은 합성된
  overrides 빌더가 필요합니다.
- `component.custom-global-actor-unsupported` — component-role 컨테이너에
  custom global actor가 붙어 있습니다. 생성되는 mounting conformance는
  nonisolated이므로 그 actor에 격리된 initializer로는 충족할 수 없습니다.
  actor를 제거하거나, main-actor 격리에는 `mainActor: true`를 쓰거나, local
  또는 root role을 사용하세요. `container.mainactor-conflict`와 마찬가지로 이름이
  `Actor`로 끝나는 actor만 인식합니다.
- `hierarchy-root.requires-container` — legacy `@DIHierarchyRoot`는 지원되는
  root `@DIContainerRole` 타입으로 이주해야 합니다.

build plugin은 module을 넘는 `@SubContainer` edge를 다음 code로 검증합니다.

- `hierarchy.unresolved-child-reference` — child 타입이 알려진 컨테이너로
  해석되지 않습니다. 네이티브 Xcode project에서는 다른 target이나 Swift
  package에 선언한 component도 여기에 해당합니다. <doc:IntegrationGuide>의
  빌드 플러그인 절을 보세요.
- `hierarchy.ambiguous-child-reference` — child 타입이 둘 이상의 컨테이너로
  해석됩니다. `fileprivate`으로 선언했거나 `private`·`fileprivate` 타입 안에
  둔 file-private child는 parent와 같은 파일에서는 동명 컨테이너보다 우선하고,
  다른 파일에서는 후보가 아닙니다.
- `hierarchy.child-not-in-workspace` (warning) — child의 컨테이너 기록이 없어
  그 edge의 교차 module 검사를 건너뜁니다.
- `hierarchy.child-not-component` — edge가 module을 넘지만 child가
  `ContainerRole.component`를 선언하지 않았습니다.
- `hierarchy.module-edge-missing` — parent module이 dependency로 선언하지 않은
  module의 child를 mount합니다.
- `hierarchy.invalid-same-name-wiring` — `with:`가 완전히 parse할 수 있는
  literal 배열이 아닙니다.
- `hierarchy.invalid-bindings` — `bindings:`가 완전히 parse할 수 있는
  child-to-parent key-path tuple literal 배열이 아닙니다.
- `hierarchy.bindings-conflicts-with-with` — 한 edge가 `with:`와 `bindings:`를
  함께 씁니다.
- `hierarchy.duplicate-with-dependency` — `with:`에 같은 dependency가 두 번
  이상 있습니다.
- `hierarchy.duplicate-binding-mapping` — `bindings:`가 한 child input을 두 번
  이상 매핑합니다.
- `hierarchy.unknown-child-input` — parent가 child의 `@Input`이 아닌 이름을
  전달합니다.
- `hierarchy.unsatisfied-dependency` — parent가 component input을 제공하지
  못하거나 타입이 다른 member를 제공합니다.
- `hierarchy.duplicate-parent` — component가 둘 이상의 parent에서 mount됩니다.
- `hierarchy.component-cycle` — `@SubContainer` 소유 관계가 rooted hierarchy에서
  순환합니다.
- `hierarchy.orphan-component` — component를 mount할 수 있는 어떤
  `ContainerRole.root` 컨테이너에서도 그 component에 도달할 수 없습니다.

## Mock generation 진단

- `mock.requires-protocol` — `@GenerateMock`가 protocol 선언이 아닌
  struct/class/enum 등에 붙었습니다. attribute를 protocol로 옮기거나
  제거하세요.
- `mock.experimental-skeleton` — protocol에 member가 없을 때 note로
  발생합니다. 매크로 plugin이 attribute를 보고 빈 mock skeleton을
  생성했음을 확인하는 신호입니다.
- `mock.unsupported-member` — 하나 이상의 protocol requirement나 protocol
  기능 때문에 mock synthesis가 불가능합니다. `static`/`class`, `init`,
  `subscript` requirement, associated type, `typealias` member, `#if` 안의
  member, `AnyObject`와 `Sendable`이 아닌 protocol 상속(`where Self:` 절 포함),
  custom global actor와 개별 격리 requirement, InnoDI의 최소 platform과
  protocol의 availability를 넘는 requirement 자체의 platform `@available`,
  `inout`과 nonescaping closure parameter, parameter pack, `rethrows`, generic
  typed `throws`, `Sendable` protocol의 generic requirement, opaque `some` 타입이
  여기에 해당합니다. 메시지에는 최대 다섯 개의 member가 한 줄로, 해당하는
  경우 이유와 함께 표시됩니다. `#if` 블록은 첫 requirement와 조건으로
  표시됩니다(예: `debugOnly (inside #if DEBUG)`). 매크로는 mock을 생성하지
  않습니다. 그런 mock은 직접 작성하세요.

지원하는 member 형태와 생성 storage layout은 <doc:AutoMock>을 참고하세요.

## Preview macro 진단

- `swiftui.preview-with-container-missing-container` —
  `#PreviewWithContainer`가 첫 번째 container expression 없이 호출됐습니다.
- `swiftui.preview-with-container-missing-closure` —
  `#PreviewWithContainer`가 preview body closure 없이 호출됐습니다.
- `swiftui.preview-with-container-missing-parameter` —
  `#PreviewWithContainer` body closure가 macro가 전달하는 container
  파라미터를 선언하지 않았습니다.

## Doctor·migration 도구 진단

`InnoDI-Doctor`와 `InnoDI-Migrate`는 이 코드를 `InnoDI.` 접두사 없이
출력합니다. Doctor는 각 코드를 `[ERROR]` 또는 `[WARNING]` 뒤에 코드와
경로(경로가 없는 코드는 `<workspace>`)를 붙여 출력하고, schema-v3 JSON
보고서에는 `diagnostics[].id`로 남깁니다. Doctor는 healthy 보고서면 `0`, 진단이나
`--apply` 뒤에도 남은 migration 변경, 실패했거나 확인되지 않은 build가 있으면
`1`, 보고서 대신 `Error:` 줄을 출력하고 멈추면 `2`, 잘못된 옵션이면 `64`로
종료합니다. `2`는 Swift source link(오류가 그 link를 알려 줍니다), 읽을 수 없거나
UTF-8로 해석할 수 없는 source, 실패한 `--apply` 쓰기 같은 경우입니다. plugin 검사와 그래프 검사는 SwiftPM이 컴파일하지 않는 DocC
catalog(`*.docc` 디렉터리)의 Swift 파일과, `InnoDI-Migrate`도 건너뛰는 nested
Git repository를 제외합니다.

- `doctor.package-manifest.missing` (error) — root에 읽을 수 있는
  `Package.swift`나 `Tuist/Package.swift`가 없고 Tuist `Workspace.swift`나
  `Project.swift`도 없거나(`Tuist.swift`만으로는 해당하지 않습니다), Doctor가
  고른 manifest가 UTF-8이 아닙니다. Swift package나 Tuist workspace root에서
  Doctor를 실행하세요.
- `doctor.toolchain.minimum` (error) — `swift-tools-version` 줄이나 Tuist
  `swiftVersion`·`SWIFT_VERSION` 값이 Swift 6.2보다 낮습니다. InnoDI를 도입하기
  전에 의도적으로 올리세요.
- `doctor.toolchain.unknown` (error) — 그 선언이 없거나 Doctor가 버전을 읽을 수
  없습니다. `Package.swift`나 `Tuist.swift`에 Swift 6.2 이상을 선언하세요.
- `doctor.analysis.empty-scope` (warning) — migration 검사가 root 아래에서 Swift
  파일을 찾지 못했습니다. Doctor는 분석하지 않은 root를 healthy로 보지
  않습니다. `--root`와 target source 경로를 확인하세요.
- `doctor.plugin.missing` (warning) — `@DIContainer`나 `@DIContainerRole`
  source를 가진 target이 리터럴 `plugins:` 배열에 `InnoDIDAGValidationPlugin`을
  넣지 않았습니다. 경로는 그 target을 선언한 manifest이며, nested package 안의
  컨테이너라면 그 package의 `Package.swift`입니다. 그 target에 plugin을
  붙이세요.
- `doctor.plugin.analysis-incomplete` (error) — Doctor가 컨테이너 source를 가진
  target이나 그 target의 plugin 연결을 증명할 수 없습니다. 리터럴 target
  `name:`·`path:`가 source를 덮지 않거나, 두 target이 똑같이 덮거나, `plugins:`
  인자가 리터럴 배열이 아니거나, root나 nested package의 `Package.swift`를 읽을
  수 없거나, root가 Doctor가 target 매핑을 읽지 않는 Tuist workspace인 경우입니다.
  남은 예제처럼 어떤 target도 선언하지 않은 디렉터리는 path를 계산하는 target과
  똑같이 보입니다. source에 target을 선언하거나, 아무것도 빌드하지 않으면
  지우세요. 그 밖에는 target의 plugin을 직접 확인하세요.
- `doctor.graph.incomplete` (warning) — 두 선언이 한 컨테이너 identity를
  공유하는 등의 이유로 Doctor가 검사하는 source의 provider
  그래프를 만들지 못해서 `--apply`에 대해 `unchanged`를 주장하지 않습니다.
  해당 target에 `InnoDI-DependencyGraph`를 실행하고 preflight 진단을
  확인하세요.

Doctor는 검사하는 source의 provider cycle에 `container.dependency-cycle`
(error)을, 아래의 차단 `migrate.*` 진단은 각각 error로 보고합니다.

`InnoDI-Migrate`는 차단 진단을 표준 오류에 `[<code>] <path>: <message>`로
출력하고 `--report` JSON의 `diagnostics`에 남깁니다. 차단 진단이 있으면 첫
쓰기 전에 멈춥니다. `--check`와 `--write`는 `2`로 종료하고, `--report`는 상태
`blocked`를 보고하며 `2`로 종료합니다. 다음 두 코드는 작업을 막지 않고
기록합니다.

- `migrate.source-update` — 실행이 바꿀 파일(`--check`의 `MIGRATE` 줄, 이때
  `1`로 종료)이나 바꾼 파일(`--write`의 `MIGRATED` 줄)입니다. `--report` JSON의
  각 `changes` 항목의 `code`이기도 합니다. 변경을 검토한 뒤 `--write`를
  실행하세요.
- `migrate.preserved-source` — 도구가 다시 쓴 source 옆에
  `.innodi-migrate-recovery-<name>-<UUID>`로 남긴 밀려난 파일을 알려 주는
  `RECOVERY` 줄입니다. `InnoDI-Doctor --apply`도 같은 줄을 출력합니다. editor를
  닫은 뒤 검토하고 더 필요 없는 사본만 지우세요.

각 변경은 파일을 다시 쓴 규칙을 `rules:` 뒤에 나열하고, `--report` JSON은
`changes[].rules`에 나열합니다.

- `migrate.feature-root` — 4.3: `@DIFeatureRoot`가
  `@SubContainer(featureRoot:)`로 옮겨집니다.
- `migrate.concrete-argument` — 5.0: 제거된 `concrete:` 인자를 지웁니다.
- `migrate.container-role` — 6.0: `@DIContainer(root:mainActor:)` 옵션과
  `@DIComponent`·`@DIHierarchyRoot` marker가 `@DIContainerRole`이 됩니다.
- `migrate.input-attribute` — 6.0: `@Provide(.input)`이 `@Input`이 됩니다.
- `migrate.parent-key-path` — 7.0: 이름 있는 root를 쓴 parent key path가
  `\Self.member`가 됩니다.
- `migrate.swiftui-import` — 7.0: `InnoDISwiftUI`의 SwiftUI re-export에 기대던
  파일이 SwiftUI를 직접 import합니다.

다음 진단은 모든 쓰기를 막습니다.

- `migrate.parse-error` — root 아래의 source가 올바른 Swift가 아닙니다. 고친 뒤
  다시 실행하세요.
- `migrate.output-parse-error` — 다시 쓴 결과가 올바른 Swift가 아니게 됩니다.
  `InnoDI-Migrate`의 결함이므로 그 파일과 함께 보고하고 그 파일은 직접
  변환하세요.
- `migrate.unqualified-ownership-ambiguous` — module 한정자 없는 InnoDI 이름
  attribute가 파일이 import하거나 root가 선언한 다른 module의 것일 수
  있습니다. <doc:MigrationGuide>대로 module 한정자를 붙이거나, 그런 attribute를
  선언하지 않는 module이면 `--trust-module <name>`을 넘기세요.
- `migrate.rewrite-target-ambiguous` — 다시 쓴 결과가 `Input`,
  `DIContainerRole`, `ContainerRole`을 써야 하는데, scan한 source나 import가 같은
  이름의 다른 선언을 가집니다. `@InnoDI.Provide(.input)`이나
  `@InnoDI.DIContainer`로 쓰거나 그 선언의 이름을 바꾸세요.
- `migrate.legacy-form-unsupported` — attribute 목록의 `#if` 절 안이나 macro
  인자처럼 rewrite가 닿지 않는 곳에 legacy 표기가 있습니다. 직접 변환하세요.
- `migrate.input-argument-unsupported` — `@Provide(.input)`의 인자 목록에 주석이나
  `escaping:` 외의 label 있는 인자가 있습니다. 직접 `@Input`으로 바꾸세요.
- `migrate.concrete-argument-unsupported` — `concrete:` 인자가 주석 없는 `true`나
  `false` 리터럴이 아닙니다. 직접 지우세요.
- `migrate.concrete-placement-ambiguous` — 직접적인 `@DIContainer` member가 아닌
  곳에 `@Provide(concrete:)`가 남아 있습니다. member로 옮기거나 인자를 직접
  지우세요.
- `migrate.feature-root-ambiguous` — 4.3 rewrite가 옮길 수 없는
  `@DIFeatureRoot`가 남아 있습니다. 직접 `@SubContainer(featureRoot:)`로
  옮기세요.
- `migrate.parent-key-path-unsupported` — `@SubContainer`나
  `@SubContainerFactory`의 parent key path에 중첩 구성 요소처럼 member 하나를
  가리키지 않는 표기가 있거나, `\Parent.member` 같은 이름 있는 root 안에 주석이
  있습니다. 각각 `\Self.member`로 쓰세요.
- `migrate.container-role-duplicate` — 한 컨테이너에 `@DIComponent`나
  `@DIHierarchyRoot` marker가 두 개 있습니다. 중복을 지우세요.
- `migrate.container-role-conflict` — 한 컨테이너가 component와 root로 동시에
  표시됐습니다. 하나만 고르세요.
- `migrate.container-option-comment` — legacy 컨테이너 옵션 안이나 rewrite가
  지우는 marker에 주석이 있습니다. 그 선언은 직접 변환하세요.
- `migrate.container-option-nonliteral` — `root:`나 `mainActor:`가 `true`나
  `false` 리터럴이 아닙니다. 리터럴을 쓰거나 선언을 직접 변환하세요.
- `migrate.swiftui-import-access-ambiguous` — 파일에 필요한 SwiftUI import의
  access를 source만으로 고를 수 없습니다.
  `--swiftui-import-access <internal|package|public>`을 넘기고, 이후의
  `--check`와 `InnoDI-Doctor`에도 같은 선택을 넘기세요. <doc:MigrationGuide>를
  참고하세요.

쓰기를 시작한 뒤 실행 중 source가 바뀌거나 쓰기가 실패한 `--write`는 `Error:`
한 줄을 출력하고 `2`로 종료합니다. 그 줄은 파일, 앞선 쓰기의 rollback 여부,
남겨 둔 모든 recovery 파일을 알려 줍니다.

## 내부 진단

- `internal.codegen-invariant` — 코드 생성기가 validation이 거부했어야
  하는 케이스를 만났습니다. 메시지에 내부 설명이 포함됩니다. 전체 진단
  텍스트와 함께 버그 리포트를 부탁드립니다.
