# 마이그레이션 가이드

버전별 업그레이드 노트입니다. 릴리스 시점의 전체 하이라이트와
breaking change 표는
[`CHANGELOG.md`](https://github.com/InnoSquadCorp/InnoDI/blob/main/CHANGELOG.md)
를 참고하세요. 이 문서는 같은 정보를 **컨슈머가 무엇을 바꿔야 하는가**를
기준으로 재구성한 것입니다.

## 개요

| From → To | 변경 카테고리 | 필요한 작업 |
|---|---|---|
| 1.x → 2.x | Validation 정책 강화 | 매크로 테스트를 다시 실행하고, 더 엄격해진 validator가 새로 발생시키는 진단을 해결하세요. |
| 2.x → 3.x | OSS baseline + governance | 코드 변경은 필요 없습니다. 내부 릴리스 도구가 legacy notes 대신 버전 섹션(7.0부터 `CHANGELOG.md`, 이전에는 `RELEASING.md`)을 읽도록 갱신하세요. |
| 3.x → 4.0 | 공개 계약 정리 | `@SubContainer`의 새로운 `withNames:`/`with:`/`bindings:` 매트릭스를 채택하세요. `_LazyCell` import를 중단하고, `_storage_` / `_override_sub_` / `_innoDISubBuild_` 예약 prefix로 시작하는 컨테이너 멤버의 이름을 변경하세요. |
| 4.0 → 4.1 | DX 강화 | `@SubContainer(... withNames:)` 마이그레이션은 필수 아닙니다. 스택드 peer-macro 컨텍스트에서는 `withNames:`를 계속 쓰고, Swift 타입 체커가 key-path를 받아주는 단일 매크로 사이트는 `with:`로 옮기세요. lock-timeout stderr 블록을 파싱하는 곳은 구조화된 필드를 읽도록 갱신하세요. |
| 4.1 → 4.2 | `@SubContainer` wiring 단순화 | 모든 `withNames:` 사이트를 `with:` key path로 교체하거나, 스택드 peer-macro 헬퍼를 manual/root 헬퍼 코드로 분리하세요. `withNames:`는 더 이상 공개 매크로 시그니처에서 받지 않습니다. |
| 4.2 → 4.3 | Feature-root 헬퍼 통합 | 새 SwiftUI feature-root 헬퍼는 스택드 `@DIFeatureRoot` 대신 `@SubContainer(featureRoot:)` 또는 `featureRoots:`로 옮기세요. `@DIFeatureRoot`는 호환성 용도로 deprecated 상태로 남습니다. |
| 4.x → 4.x+1 (experimental) | `@GenerateMock` opt-in | RFC 0001의 1-3단계는 **experimental**로 제공됩니다. Attribute는 안정적이지만 생성되는 mock 형태는 바뀔 수 있습니다. 도입은 opt-in입니다. <doc:AutoMock>을 참고하세요. |
| 5.x → 6.0 | 명시적인 input과 container role 표기 | `@Provide(.input)`을 `@Input`으로, hierarchy/isolation marker를 `@DIContainerRole`로 바꾸세요. [5.x → 6.0](#5x--60-어휘)을 참고하세요. |
| 7.0 → 7.1 | `@GenerateMock` 정식화(GA) | 대부분의 코드는 소스 변경이 필요 없습니다. 생성되는 mock 형태에도 semantic versioning이 적용됩니다. `@GenerateMock`은 이제 requirement 자체의 platform `@available`이 InnoDI 최소 platform보다 늦은 경우와 `Sendable`·`AnyObject`가 아닌 `where Self:` 상속을 거부합니다. `.shared` child의 hosted feature root는 `close:`가 deprecated되고, `InnoDI-Doctor`는 무시하던 옵션을 거부합니다. build plugin은 같은 이름의 `fileprivate`·Tuist module 컨테이너 때문에 모호하던 `Lazy`·`Provider` 인자를 통한 의존성 cycle을 이제 보고할 수 있고, 초기화 중에 해석된 `Lazy`·`Provider` handle의 trap 문구가 바뀌었습니다. build plugin 실패를 피하려고만 바꾼 이름과 root role은 되돌릴 수 있습니다. 모든 업그레이드 조치는 `CHANGELOG.md`에 있습니다. <doc:AutoMock>을 참고하세요. |
| 6.x → 7.0 | Parent key path 정규화, 명시적 SwiftUI import, typed prewarm, 선택적 owned 비동기 수명 관리 | 서브컨테이너 parent key path를 `\Self.member`로 쓰고, `InnoDISwiftUI`를 import하는 파일에서 SwiftUI도 import하세요. `InnoDI-Migrate`가 둘 다 처리합니다. macOS target을 14로 올리고 host owner 관찰을 Observation으로 옮기세요. key path prewarm 호출은 직접 옮기세요. Owned preparation과 override helper는 선택적인 추가 API입니다. [6.x → 7.0](#6x--70)을 참고하세요. |
| 4.x → 5.0 | 공개 계약 강화 | `concrete:`와 `@DIFeatureRoot`를 제거하고, 지원 선언 매트릭스, actor에 맞는 접근, graph JSON schema v2를 적용하세요. `@GenerateMock`는 독립된 GA 기준을 통과할 때까지 experimental 상태를 유지합니다. |

표의 각 행은 과거 버전 사이의 변경이며 서로 바꿔 쓸 수 있는 현재 API 예제가
아닙니다. 여러 버전을 건너뛴다면 해당하는 변경을 모두 적용하고 6.x → 7.0
안내로 마무리하세요.

이후 본문은 사용자가 보통 필요로 하는 순서대로 — 먼저 4.1 → 4.2 wiring
단순화, 그 다음 4.0 → 4.1 운영 강화, 그 다음 5.0 surface와
이전 버전 hop — 으로 펼쳐집니다.

---

## 6.x → 7.0

InnoDI 7.0에는 아래 macro-first API가 포함됩니다. 각 항목은 필요한 소스 또는
의존성 변경과 적용 방법을 적습니다. 먼저 읽기 전용 검사를 실행하세요.
Migrator는 아래에 명시한 규칙만 처리하며 typed prewarm이나 owned 수명 관리로
자동 전환하지 않습니다.

### Parent key path는 `\Self.member`로 씁니다

`@SubContainer(with:)`와 `@SubContainer(bindings:)`, `@SubContainerFactory(bindings:)`의
`parent:` 쪽은 `\Self.member`를 요구합니다. InnoDI는 항상 멤버 이름만
읽었으므로 `\AppContainer.config` 같은 이름 있는 루트는 선언 컨테이너와
대조된 적이 없습니다. 7.0은 이를 `sub.noncanonical-parent-key-path`와
fix-it으로 거부합니다. `\Self.config.baseURL` 같은 중첩 컴포넌트는 예전에
마지막 컴포넌트만 연결했습니다. 7.0은 이를 `sub.invalid-same-name-wiring`
또는 `sub.invalid-bindings`로 거부합니다.

`InnoDI-Migrate`는 이름 있는 루트를 `\Self`로 바꾸고 중첩 컴포넌트는
막습니다.

```bash
swift run InnoDI-Migrate --root /path/to/consumer --check
swift run InnoDI-Migrate --root /path/to/consumer --write
```

검사가 `migrate.unqualified-ownership-ambiguous`를 보고하면, 그 파일이 다른
`SubContainer`나 `Provide` 매크로처럼 같은 이름의 속성을 선언할 수 있는 모듈을
import한다는 뜻입니다. 메시지에 그 모듈이 나열됩니다. 속성을
`@InnoDI.SubContainer`처럼 한정하거나, InnoDI와 같은 이름의 속성이나 매크로를
선언하지 않는 모듈마다 `--trust-module <name>`을 붙여 다시 실행하세요. 앱은 보통
자기 모듈을 이렇게 신뢰합니다.

```bash
swift run InnoDI-Migrate --root /path/to/consumer --check --trust-module Domain --trust-module Features
```

신뢰한 모듈이 있어도, 검사한 소스에서 같은 이름의 선언을 찾으면 그대로
차단합니다. `\Self.member`는
InnoDI 6.0에서도 컴파일되므로 업그레이드 전에 재작성해 둘 수 있습니다.

다음 두 경우에도 추측하지 않고 차단합니다. 속성 목록의 `#if` 절이나 macro 인자
안처럼 재작성이 닿지 않는 레거시 표기는 `migrate.legacy-form-unsupported`를
보고하므로 직접 옮기세요. 재작성 결과가 검사한 소스에 이미 선언된 `Input`이나
`ContainerRole` 같은 이름을 만들게 되면 `migrate.rewrite-target-ambiguous`를
보고하므로, 속성을 `InnoDI.`로 한정하거나 해당 선언의 이름을 바꾸세요.

### Override builder는 가려지지 않은 Swift 타입 한정자가 필요합니다

Provider 또는 sub-container override slot이 있는 생성된 `Overrides` builder에는
이제 `set(_:to:)`와 `useDefault(_:)`가 포함되며, 두 메서드의 시그니처는
`Swift.WritableKeyPath`를 사용합니다. 앱에서 이 helper를 호출하지 않아도 소스
호환성에 영향을 줍니다. Slot이 있는 일반 동기 컨테이너와 `validateDAG: false`
컨테이너에서도 타입 위치의 `Swift`가 표준 라이브러리 모듈로 해석되어야 합니다.
비어 있거나 input만 있는 builder에는 slot이 없으므로 두 helper를 생성하지 않으며,
이 helper로 인한 한정자 요구사항도 추가되지 않습니다.

보이는 타입 또는 typealias `Swift`의 이름을 바꾸거나, 그 선언이 보이지 않는
scope로 컨테이너를 옮기세요. Full-source plugin은 같은 target, enclosing scope,
상속 및 보이는 imported 타입이 한정자를 가리면 `container.reserved-module-name`을
보고합니다. 값 이름 `Swift`는 이 타입 전용 helper에서 계속 안전하며, 사용하지
않는 `InnoDI`와 `_Concurrency` 한정자는 기존 규칙을 유지합니다. 상속된 타입도
`Swift`를 가릴 수 있으므로, SDK나 바이너리만 있는 superclass를 검증할 수 없는
class 안의 slot이 있는 컨테이너는 이제 `generated-qualifier.inheritance-unverifiable`을
보고할 수 있습니다. 컨테이너를 파일 scope 또는 class가 아닌 namespace로
옮기거나, superclass chain을 인덱싱할 수 있는 소스로 제공하세요.
`InnoDI-Migrate`는 이 변경을 자동 적용하지 않습니다.

### InnoDISwiftUI가 더 이상 SwiftUI를 re-export하지 않습니다

예전에는 `import InnoDISwiftUI`만으로 모든 SwiftUI 이름이 보였습니다. 7.0에서도
InnoDI는 계속 re-export하지만, SwiftUI를 쓰는 파일은 SwiftUI를 직접 import해야
합니다. SwiftUI를 생성 코드에서만 쓰는 파일도 마찬가지입니다.
`@SubContainer(featureRoot:)` helper와 `@DIEnvironmentBridge`는 `SwiftUI.`로
한정한 이름으로 확장되고, 이 이름은 파일이 SwiftUI를 import할 때만 해석됩니다.
import가 없으면 `cannot find type 'Text' in scope` 같은 오류로 실패합니다.

`InnoDI-Migrate`는 같은 조건부 범위에 전체 SwiftUI import를 추가하고 import의
attribute, 주석, 들여쓰기를 보존합니다. `import struct SwiftUI.Text` 같은 범위
import는 SwiftUI의 모든 이름을 제공하지 않습니다. Exported InnoDISwiftUI
import에는 `@_exported public import SwiftUI`를 추가하여 import 기본값 설정과
관계없이 client가 계속 SwiftUI를 볼 수 있게 합니다.

소스 문법만으로 접근 수준을 정할 수 없는 경우가 있습니다. 암시적 접근 수준은
다른 파일의 명시적 import와 충돌하고, 쓰지 않는 `public import`는
warnings-as-errors 빌드에서 실패할 수 있습니다. 이때는
`migrate.swiftui-import-access-ambiguous` 진단으로 모든 쓰기를 차단합니다.
타깃의 SwiftUI 사용을 검토한 뒤 해당 root에 적용할 접근 수준을 선택하세요.

```bash
swift run InnoDI-Migrate --root /path/to/target-sources --write --swiftui-import-access internal
```

package 또는 공개 API에 SwiftUI 타입이 나타나면 `package` 또는 `public`을 선택하세요. 이미 충분한 접근
수준의 import는 낮추지 않으며 exported import는 항상 public으로 유지합니다.
선택은 해당 migration root에 적용되고 도구는 타깃 구성을 알 수 없으므로,
타깃마다 선택이 다르면 더 좁은 root를 사용하세요. 변환 후에는 소비자의 원래
import 기본값과 경고 설정으로 빌드하세요. 같은 선택으로 다시 실행한 변환은 결과가 같지만,
같은 타깃 안에서 접근 수준이 다르면 API에 필요한 파일에 먼저 전체
`package`/`public` SwiftUI import를 직접 추가하고, 나머지 파일에는
`--swiftui-import-access internal`로 다시 실행하세요. 기존의 더 높은 접근
수준은 유지합니다. 소스 변환 성공이 컴파일러의 타입·접근 검사를 대신하지는
않습니다.
새로운 명시적 `internal`/`package` import를 선택하기 전에 같은 타깃의 다른
파일에 있는 암시적 SwiftUI import도 접근 수준을 명시하세요. flag는 그 peer
import를 고치지 않습니다. 암시적 import와 non-public 명시적 import가 섞이는
계획은 차단되며, 충돌하는 두 import가 같은 실행에서 함께 새로 생기는 경우도
마찬가지입니다. 일부 파일만 기록하지 않습니다. 진단을 피하려고
모든 import를 public으로 올리지 말고 타깃 경계와 import 기본값을 검토하세요.

선택해서 변환한 root는 같은 선택으로 검사하고 `InnoDI-Doctor`에도 넘기세요.

```bash
swift run InnoDI-Migrate --root /path/to/target-sources --check --swiftui-import-access internal
swift run InnoDI-Doctor --root /path/to/package --swiftui-import-access internal
```

선택 없이 검사하면 `InnoDISwiftUI` import의 visibility보다 낮은 명시적
`internal`·`package` SwiftUI import는 계속 `migrate.swiftui-import-access-ambiguous`로
보고됩니다. 소스만으로는 제거된 re-export에 공개 API를 기대던 미변환 파일과
구별할 수 없기 때문입니다.

### Feature-root hosting 명시

identity/close overload를 쓰려면
`featureRoots: [FeatureRoot(RootView.self, hosted: true)]`로 요청하고 부모 컨테이너와
같은 파일에서 `SwiftUI`, `InnoDISwiftUI`를 import하세요. 기존
`featureRoot: RootView.self`와 host를 요청하지 않은 `FeatureRoot(...)`는 직접
생성하는 0-argument helper를 유지합니다. 이전에는 모듈이 검색되기만 하면
파일의 import 여부와 무관하게 host overload가 생겨 다른 타깃의 빌드 순서로
소비자가 깨질 수 있었습니다. 마이그레이터는 앱이 host 소유권을 원하는지 추측하지 않습니다.

### macOS 14와 Observation 기반 host owner

`InnoDISwiftUI`가 모든 플랫폼에서 Observation framework를 쓸 수 있도록 macOS
최소 버전이 13에서 14로 올라갑니다. 다른 최소 버전은 그대로입니다. iOS 17,
tvOS 17, watchOS 10, visionOS 1입니다.

`DIContainerHostOwner`는 이제 `ObservableObject` 대신 `@Observable` class입니다.
관찰되는 property는 여전히 `phase` 하나이고, `DIContainerHost`는 owner를
`@StateObject` 대신 `@State`에 보관합니다. 아래 변경은 앱 설정에 따라 다르므로
직접 적용하세요.

- InnoDI를 링크하는 macOS deployment target이 14보다 낮다면 올리세요.
- `owner.$phase`와 `owner.objectWillChange` 구독을 `withObservationTracking`으로
  바꾸거나, SwiftUI view에서 `owner.phase`를 읽으세요.
- `@StateObject var owner = DIContainerHostOwner()`를
  `@State var owner = DIContainerHostOwner()`로 바꾸세요.

Observation은 `@Published`와 마찬가지로 새 값이 저장되기 전에 `onChange`
handler를 호출합니다. handler 안이 아니라 변경 뒤에, 예를 들어 view나 task에서
`owner.phase`를 읽으세요.

### 비동기 parent는 child input으로 쓸 수 없습니다

`@SubContainer` child input을 비동기 parent member에 연결하면 이제
`sub.async-parent-member`로 실패합니다. 6.0에서는 같은 연결이 생성된 child
생성 코드 안에서 무관한 missing-member 오류로 컴파일에 실패했으므로, 컴파일되던
소스가 바뀌지는 않습니다. 동기 parent member를 연결하거나, parent member를
await한 뒤 child를 직접 생성하세요. `@SubContainerFactory(bindings:)`는
`provide.with-dependency-requires-synchronous-provider` 대신 같은 코드로
보고합니다. 그 child input을 `@Input(.assisted)`로 바꾸고 await한 값을
factory에 전달하세요.

### 비동기 shared 작업의 시작 시점 선택

7.0은 `initialization: .onDemand`와 `asyncFactory:`를 함께 받습니다. 기존 eager
provider는 바뀌지 않습니다. 비동기 생성 형태는 아래 표로 고르세요.

| 필요 | 선언 |
|---|---|
| 초기화 중에 시작하고 취소하지 않음 | `@Provide(.shared, asyncFactory:)` |
| 첫 읽기에서 시작하고 소유자가 닫을 수 있음 | `@Provide(.shared, initialization: .onDemand, asyncFactory:)` |
| 읽을 때마다 새 값 생성 | `@Provide(.transient, asyncFactory:)` |
| 상태 관찰, 선택한 shared 그래프 준비, 실패 후 재시도 | `generateOwned: true`로 생성 owner를 사용하고, 명시적인 custom 수명 adapter에는 ``DIAsyncScope`` 유지 |

eager provider를 `.onDemand`로 옮기면 accessor가 `get async throws`로 바뀝니다.
`try` 없이 읽던 consumer는 `try`를 추가해야 하고, throw하지 않는 `async`
factory를 쓰는 sibling consumer는 `async throws`를 선언해야 합니다. 컨테이너를
소유한 기능이 끝나는 지점에서 `closeAsyncProviders()`를 호출하세요. 수명 계약은
<doc:Provide>를 참고하세요.

### Key path prewarm 호출을 typed selection으로 전환

기존 동기 prewarm 사용자에게 필요한 소스 변경입니다.
`try container.prewarm(\FeatureContainer.metrics)`를
`container.prewarm(.metrics)`로 바꾸고 빈 호출의 `try`도 제거하세요. 생성 메서드는
throw하지 않으며 선택 순서, shared cache의 identity, 선택하지 않은 provider의
지연 생성을 유지합니다. 지원하지 않는 provider는 컴파일 단계에서 거부됩니다.
`DIPrewarmError` 선언은 남지만 이 메서드는 더 이상 해당 오류를 throw하지 않습니다.

`InnoDI-Migrate`는 이 호출을 재작성하지 않습니다. 동적 `PartialKeyPath` 값과
generic adapter는 해당 container의 생성된 `_InnoDIPrewarmProvider` token이나
명시적인 warming closure로 직접 옮기세요. key path fallback은 없습니다.
동기 on-demand shared provider에만 case가 있고 container마다 token 타입이
다릅니다. Getter의 가시성이 더 좁아도 case는 container의 가시성을 따릅니다.
`PrewarmProvider`라는 일반 이름 alias는 생성하지 않습니다. <doc:Provide>를 참고하세요.

### Owned preparation과 단일 작업 cleanup의 선택적 도입

두 container macro의 `generateOwned: true`는 별도 생성 경로를 추가하며 기존
initializer 호출의 동작은 유지합니다. 직접 override에는 `makeOwned`, 필수 throwing
`Overrides` builder에는 `makeOwnedWithOverrides`를 사용하세요. 둘 다 준비 완료가
아니라 setup과 eager 작업 admission 후 반환합니다. 반환된 owner에서
`prepare(.service)`는 report를 반환하고 `requireReady(.service)`는 준비되지 않은
entry가 있으면 ``DIAsyncPreparationFailure``를 throw합니다.
`retryAndRequireReady(.service)`는 retry transaction을 한 번 수행합니다.

오래 유지하는 owner는 명시적으로 `await owner.close()` 해야 합니다. 한 작업에는
생성된 `withPrepared`를 사용하면 선택한 async graph를 준비하고, 준비 완료 후에만
operation을 실행하며, 반환하거나 throw하기 전에 close를 기다립니다. 이 helper는
async shared provider가 있는 owned container에만 생성됩니다. 준비 실패는 원래
factory 오류가 아니라 report를 담습니다. 취소와 오류 우선순위는
<doc:OwnedContainers>를 참고하세요.

6.0에 있던 preparation API의 취소 동작도 7.0에서 바로잡습니다. 호출자를
취소했다고 provider까지 `cancelled`로 보고하지 않습니다.
`DIAsyncScope.prepare()`는 실제 상태를 반환하며,
`DIAsyncPreparationPlan.prepare(_:)`는 호출자 취소에 `CancellationError`를 던집니다.
Provider 실패/취소가 담긴 report와 이 오류를 구분해 처리하세요. Owner가 열려
있다면 다른 취소되지 않은 호출자가 retry 없이 실행 중인 작업을 기다릴 수
있습니다. Retry는 provider 자체가 실패하거나 취소된 뒤에만 가능합니다.
`withPrepared`는 여전히 새 owner를 닫은 뒤 취소를 전달합니다.

`owner.container`는 별도의 nominal view 타입입니다. async getter에는 `try await`가
필요하며 원래 container 타입 annotation, key path, custom method와 protocol
conformance는 옮겨지지 않습니다. Consumer를 구체적인 service나 생성 view 타입으로
바꾸세요. 복사본은 같은 async scope와 close 경계를 공유합니다. Close는 이후 async
읽기를 막지만 이미 반환한 service나 동기 getter를 무효화하거나, 빌린 child를
소유하거나, 취소를 무시하는 factory의 종료를 기다리지 않습니다. 동기 transient
값과 지원되는 `Lazy`/`Provider` handle은 문서에 명시된 읽기별 동작을 유지합니다.

Opt-in에는 `validateDAG: true`가 필요합니다. Async transient, assisted, collection,
transient child, feature root와 custom global actor 형태는 지원하지 않습니다.
직접 선언한 `makeOwned`나 `makeOwnedWithOverrides`는 opt-in 전에 이름을 바꾸세요.
`withPrepared`는 owned async graph가 helper를 생성할 때만 바꾸면 됩니다.
`_InnoDI` namespace는 계속 예약됩니다. Non-owned container에는 이 owner helper
이름 제한이 추가되지 않습니다.

별도 옵션인 `initializationOrder: ContainerInitializationOrder.dependency`도
추가 API입니다. 기본값은 선언 순서이며 dependency 순서를 선택하기 전에 factory의
관찰 가능한 부수효과를 검토하세요. <doc:DIContainer>를 참고하세요.

### 테스트 override와 strict preflight의 선택적 명시

기존 override 대입은 계속 동작합니다. `overrides.set(\.optional, to: nil)`은
명시적인 optional nil 값을 기록합니다. Field에 `nil`을 대입하거나
`overrides.useDefault(\.optional)`을 호출하면 live factory를 사용합니다. Transient
값 override는 읽을 때마다 저장한 같은 값을 반환하며 새 값을 만드는 factory로
바뀌지 않습니다.

`InnoDITesting`에서 `preset.applyValidated`를 `withPrepared`의 `overrides:` 등을
포함한 throwing override builder에 전달하면 preset을 적용하고 live 생성 전에
표시된 effect의 strict override 요건을 확인합니다. 표시하지 않은 effect는
검증하지 않습니다. 기존 `validated(base:profile:)`로 custom policy를 선택할 수
있으며 `applyValidated`가 throw해도 적용한 mutation은 남습니다. MainActor 격리와
preset의 `@Sendable` capture 계약도 유지됩니다. Actor에 묶인 값에는 격리된
override closure를 사용하세요.

### SwiftSyntax 604.0.0

InnoDI 7.0은 SwiftSyntax를 정확히 `604.0.0`으로 요구합니다. 의존성 그래프의 모든
패키지가 이 버전에 맞아야 하므로, 다른 매크로 패키지를 먼저 604.0.0으로 올리거나
그 패키지들이 지원할 때까지 InnoDI 6.x에 머무르세요. Xcode 27(Swift 6.4)은
InnoDI의 매크로를 맞는 SwiftSyntax prebuilt로 빌드합니다. Xcode 26.x(Swift 6.3)와
Swift 6.2는 SwiftSyntax를 source로 컴파일하므로 clean 빌드는 느려지지만 동작은
달라지지 않습니다.

7.0.2 이후 버전은 `603.0.2...604.0.0`을 허용합니다. 다른 SwiftSyntax 제약이
없는 graph를 새로 해석하거나 `swift package update`를 실행하면 `604.0.0`이
선택되고, 기존 `Package.resolved`는 고정된 버전이 범위 안에 있는 동안
유지됩니다. 다른 매크로 패키지가 `604.0.0` 아래로 제한한 graph는 두 범위가
겹칠 때 해석에 실패하는 대신 해석되며, 현재는 `603.0.2`로 해석됩니다.

---

## 4.2 → 4.3

### Feature-root 헬퍼를 `@SubContainer`로 이동

```swift
// Before
@SubContainer(scope: .shared, with: [\Self.config])
@DIFeatureRoot(DashboardRootView.self)
@DIFeatureRoot(DashboardShellView.self, as: "dashboardShell")
var dashboard: DashboardContainer

// After
@SubContainer(
    scope: .shared,
    with: [\Self.config],
    featureRoots: [
        FeatureRoot(DashboardRootView.self),
        FeatureRoot(DashboardShellView.self, as: "dashboardShell")
    ]
)
var dashboard: DashboardContainer
```

단일 root view만 필요한 일반 케이스는 더 짧은 형태를 권장합니다.

```swift
@SubContainer(scope: .shared, with: [\Self.config], featureRoot: DashboardRootView.self)
var dashboard: DashboardContainer
```

생성되는 헬퍼 이름은 그대로입니다. default root는 여전히
`dashboardRootView()`를 만들고, `"dashboardShell"` alias는
`dashboardShellRootView()`를 만듭니다. 차이는 소유권입니다. 헬퍼 생성이
이제 `@DIContainer` member expansion에 속하므로 같은 프로퍼티에
`@SubContainer`와 다른 peer macro를 스택할 필요가 없습니다.

4.3에서는 `@DIFeatureRoot`를 deprecated compatibility macro로 유지했지만,
InnoDI 5.0에서는 제거합니다. 업그레이드하기 전에 남은 call site를 모두
`featureRoot:` / `featureRoots:`로 옮기세요.

---

## 사내 v1-v3 사용자가 4.x로 옮길 때

모듈형 monorepo에서 초기 InnoDI를 이미 쓰고 있었다면,
4.x 업그레이드는 단순한 package version bump가 아니라 validation과 공개
계약 정리로 다루는 편이 안전합니다.

권장 순서:

1. 4.x package dependency를 추가하고, 먼저 DAG plugin 없이 한 target을
   빌드합니다.
2. macro diagnostic을 먼저 해결합니다: reserved generated prefix, missing
   factory, concrete opt-in, container type 내부 custom `init` 선언.
3. nested container wiring을 `with:` 또는 `bindings:`로 옮긴 뒤 hierarchy
   validator를 켭니다.
4. target에 `InnoDIDAGValidationPlugin`을 붙이고, derived data가 shared
   volume에 있다면 `--scratch-path`를 local disk로 옮깁니다.
5. `Tools/check-docs-code-blocks.sh`와 strict-concurrency test를 repo gate에
   넣어 예제와 내부 튜토리얼이 drift되지 않게 합니다.

기존 call site를 보존하려고 InnoDI 위에 runtime service locator를 덮지
마세요. 그렇게 하면 4.x 라인의 핵심 가치인 reviewability와 graph validation을
잃습니다. 경계 예시는 <doc:AntiPatterns>를 참고하세요.

---

## 4.1 → 4.2

### `@SubContainer(... withNames:)` 제거

```swift
// Before
@SubContainer(scope: .shared, withNames: ["config", "apiClient"])
var feature: FeatureContainer

// After
@SubContainer(scope: .shared, with: [\Self.config, \Self.apiClient])
var feature: FeatureContainer
```

`withNames:`는 더 이상 공개 `@SubContainer` 시그니처, 매크로 파서,
build-support hierarchy validation 어디에도 존재하지 않습니다. 대부분의
사이트는 `with:`로 직접 옮겨야 합니다. key-path 자동완성과 IDE 리팩터링
시 rename 안전성이 그 이유입니다.

이전에 `@SubContainer`를 다른 peer 매크로와 같은 프로퍼티에 스택해서
Swift의 key-path 순환 참조 한계를 우회하기 위해 `withNames:`를 썼다면,
문자열 escape hatch를 유지하지 말고 헬퍼 생성을 분리하세요. 예를 들어
`@SubContainer(scope:with:)`를 컨테이너 멤버에 두고, 생성된 자식
컨테이너로부터 root view를 만드는 작은 extension 메서드를 추가합니다.

`bindings:`는 자식 라벨과 부모 멤버 이름을 명시적으로 다시 매핑하는
형태로 그대로 남아 있고, `with: []`는 명시적 빈 same-name subset으로
`Child()`를 호출합니다.

### Validation 플러그인 state 디렉토리

DAG validation build plugin은 이제 lock/cache 상태를
`<package>/.build` 대신 SwiftPM의 `pluginWorkDirectoryURL` 하위에
저장합니다. 이렇게 해서 호출자가
`swift build --scratch-path /tmp/innodi-cache`로 SwiftPM scratch 경로를
옮기면 unsafe한 패키지 루트 파일시스템에서 상태가 분리됩니다.

lock 진단을 보려면 검사하고 싶은 scratch/플러그인 state 디렉토리를
`swift run InnoDI-DependencyGraph --diagnose-lock <path>`에 넘기세요.

### 문서 스니펫 게이트

릴리스와 PR 게이트가 이제 `Tools/check-docs-code-blocks.sh`를
실행합니다. `<!-- innodi:compile -->` 마커가 바로 앞에 붙은 Swift fenced
블록만 컴파일되므로, 설명용 스니펫은 마커 없이 두고 contract 스니펫이
어긋나면 CI가 실패합니다.

---

## 4.0 → 4.1

### Lock-timeout stderr 포맷 변경

validation coordinator의 lock-timeout 진단이 한 줄짜리 메시지에서
구조화된 다중 행 블록으로 바뀌었습니다. 이전 문구
(`Timed out waiting for validation coordinator lock at '...'`)를
grep하던 CI 스크립트는 다음 구조 필드로 옮기세요.

```text
path:        <the lock path>
waited:      <seconds>s
holder pid:  <pid>
holder age:  <seconds>s
boot id:     <id>
```

종료 코드 `1`과 metrics artifact의 `reasonCodes` 배열만 읽고 있다면
변경할 필요는 없습니다.

### 파일시스템 안전 가드 — unsafe scratch 경로 opt-in

빌드가 SPM scratch 디렉토리를 **NFS**, **SMB**, **CIFS**, **WebDAV**,
또는 일부 FUSE 기반 파일시스템 위에 두고 있다면, coordinator가 이제
lock 획득을 거부합니다. 둘 중 하나를 선택하세요.

1. scratch 경로 이동: `swift build --scratch-path /tmp/innodi-cache`
2. unsafe 경로 opt-in: `INNODI_ALLOW_UNSAFE_LOCK=1 swift build`
   (coordinator는 여전히 경고를 출력하므로 bypass는 CI 로그에서
   감사 가능합니다.)

로컬 APFS / HFS+ / ext4 / btrfs / xfs / tmpfs 빌드는 변경이 필요 없습니다.

### 매크로 합성 `fatalError` 트랩 제거

`@Provide(.transient)`가 잘못된 입력(factory 누락, 와일드카드 파라미터,
미지정 scope)에 대해 합성하던 런타임 `fatalError("...")`에 의존했다면,
이 트랩은 사라졌다는 점을 인지하세요. 같은 조건은 이제 build-time
진단과, accessor가 빠져나간 프로퍼티에서 발생하는 Swift 컴파일러의
"stored property has no initial value" 에러를 발생시킵니다.

이 트랩을 런타임 게이트로 의존하던 호출자에게만 source-incompatible
하지만 — 그런 호출자는 거의 없을 것으로 보지만 — 완전성을 위해 적어둡니다.

### `ValidationReasonCode.unsafeFilesystem` (artifact 변경)

validation metrics JSON artifact를 파싱한다면 `unsafe-filesystem`
케이스를 추가하세요. FS 가드가 fail-fast할 때 `reasonCodes` 배열에
나타납니다. 필드가 `[String]`이고 항상 open이었기 때문에 schema bump는
없습니다.

### 새 운영 도구

쓸 의무는 없지만 유용할 수 있는 두 가지 추가:

- `swift run InnoDI-DependencyGraph --diagnose-lock [<scratch-path>]` —
  파일시스템 클래스, 환경 변수 override, 활성/stale lock 파일과 메타데이터를
  출력합니다. CI에서 발생하는 `lock-contention-timeout`의 runbook입니다.
- `Tools/check-no-fatalerror-in-macros.sh` — 매크로 plugin 소스에 직접적인
  `fatalError(...)`가 하나라도 들어오면 CI를 실패시키는 레포지토리 로컬
  가드입니다. 런타임 invariant 경로는 숨겨진 `_innoDITrap` entry point를
  사용합니다.

---

## 5.x → 6.0 어휘

6.0 소스 어휘는 외부 input을 provider lifetime과 분리하고 hierarchy/isolation
의도를 `@DIContainer`에 포함합니다.

```swift
// Before
@DIComponent
@DIContainer(mainActor: true)
struct FeatureContainer {
    @Provide(.input) var config: FeatureConfig
}

// After
@DIContainerRole(
    role: ContainerRole.component,
    mainActor: true
)
struct FeatureContainer {
    @Input var config: FeatureConfig
}
```

`@DIHierarchyRoot`와 `@DIContainer(root: true)`의 조합 대신
`@DIContainerRole(role: ContainerRole.root)`를 사용하세요. 어느 marker도 없이
`@DIContainer(mainActor: true)`를 쓰던 container는 role 매크로가 `role:`을
요구하므로 `@DIContainerRole(role: ContainerRole.local, mainActor: true)`가
됩니다. 6.0에서 `InnoDI-Migrate --check`, `--report`, `--write`는 새
spelling을 기계적으로 적용하고 `validateDAG`와 `escaping`을 보존하며, 여러 번
실행해도 결과가 같습니다. Migrator는 주석 처리됐거나 동적이거나 충돌하는 role
site를 그대로 두고, 의도를 추측하는 대신 차단 진단을 출력합니다.

`@Input(.assisted)`는 값이 child factory를 호출할 때 전달된다는 것을
기록합니다. 6.0에서는 source-visible nested
`@AssistedFactory(...static:...assisted:...) struct AssistedFactory {}`를
선언하고, parent가 `@SubContainerFactory(Child.self, bindings: ...)`로 이를
소유하게 하세요. Whole-source validation은 모든 일반 child input을 정확히 한
번씩 binding하도록 요구하고, static binding 목록에 들어간 assisted input은
거부합니다. RFC 0006은 이 spelling을 승인합니다. 5.x에 고정한 pilot 프로젝트는
안정된 6.0 계약을 채택하기 전에 마이그레이션하세요.

`_InnoDIMultibindingPrototype(members: ["first", "second"])`는 주입 가능한
direct collection 선언으로 바꾸세요.

```swift
@Multibinding([\Self.first, \Self.second])
var services: [any Service]
```

현재 7.0.x에서 contributor는 배열 원소 타입에 **할당 가능**하면 되며 타입
표기가 정확히 같을 필요는 없습니다. <doc:Composition>을 참고하세요. 아래
문단은 원래 6.0 전환 당시의 규칙을 기록합니다.

Contributor key path 순서가 곧 출력 순서입니다. Contributor는 작성된 타입이
배열 원소 타입과 정확히 일치하는 동기 direct managed dependency여야 합니다.
Collection은 contributor의 lifetime과 override를 보존하고, 그 자체도 다른
provider에 주입할 수 있으며, 자체 테스트 override를 가집니다. 대체된 SPI는
공개 `@Multibinding`이 그 ordered-collection 계약을 넘겨받은 뒤 제거됐습니다.
Preparation 버전에 고정한 consumer는 6.0을 채택하기 전에 공개 spelling으로
마이그레이션해야 합니다.

Keyed·provider 기반 collection이나 그 밖에 factory로 만든 collection은 graph
identity를 runtime 조합과 분리해 선언합니다.

```swift
@Provide(
    .transient,
    collection: .keyedProviders([
        .init(key: "auth", contributor: \Self.auth),
        .init(key: "logging", contributor: \Self.logging),
    ]),
    factory: makeProviders()
)
var providers: DIKeyedProviderCollection<String, any Service>
```

`@Provide(collection:)`에는 닫힌 literal 형태인 `.ordered`, `.keyed`,
`.providers`, `.keyedProviders`만 허용됩니다. Explicit empty 배열도 유효하며
metadata 생략과 구별됩니다. Key·순서·canonical contributor ID·contributor가
선언한 lifetime은 graph 계약입니다. InnoDI는 factory body를 검사하거나 module
member를 탐색하지 않고 암묵적 last-wins 규칙도 적용하지 않습니다.

6.0에서 Graph JSON consumer는 schema v6로 옮겨야 합니다. v5는 v4 provider 계약에
더해 각 factory parameter의 canonical provider ID와 eager/`Lazy`/`Provider`
종류를 기록합니다. fixed/assisted child ownership도 canonical child input ID와
parent provider ID의 binding pair를 직렬화합니다. v6는 collection kind, key, 순서,
contributor ID, contributor lifetime을 추가합니다. 줄과 열 이동은 계속 진단
metadata로만 취급하지만 endpoint, deferred kind, collection metadata 변경은
계약 변경입니다. `--diff`는 이전 schema, binding 배열 누락, 잘못된 collection
metadata를 명시적으로 거부하므로 `--check-contract`를 켜기 전에 before/after
baseline을 모두 같은 6.0 도구로 다시 만드세요.

`--why`와 `--dependents`는 qualifier 없는 selector를 container와 provider
namespace에서 함께 확인합니다. 같은 spelling이 양쪽에 존재하면 후보 목록과
함께 실패하므로 `container:<selector>` 또는 `provider:<selector>`로 다시
조회하세요. Exact graph ID는 기존 대상을 그대로 선택합니다.

### 생성 코드의 runtime trace

6.0 컨테이너 initializer, component dependency initializer,
`withOverrides` overload에는 마지막에 기본값이 있는 `_innoDITrace:` 파라미터가
추가됩니다. 기본값이 ``DITraceContext/disabled``이므로 기존 호출은
source-compatible합니다. runtime event를 schema-v6 graph provider와 연결하려면
graph target ID를 runtime module 이름으로 매핑한 ``DITraceContext``를 만들고
컨테이너 생성 시 전달하세요. 생성 provider가 factory 시작과 terminal 결과,
override, cache hit, async/on-demand wait 관계를 자동 기록하므로 application
코드에 provider ID를 복사할 필요가 없습니다.

Trace event decoder는 6.0의 `ownerID`, `generation`, `origin`,
`relatedProviderID`, `relatedInstanceID` 필드와 `waitStart`, `waitEnd` kind를
허용해야 합니다. Event에는 provider identity, UUID, generation, origin, 관계,
kind, monotonic time만 있으며 input, result, token, error 값, service 설명은
포함하지 않습니다. Factory 내부에서 불투명하게 시작한 runtime 작업은 자동
trace 범위 밖입니다.

---

## 4.x → 5.0

5.0은 매크로 surface를 더 늘리기 전에 compiler와 graph의 공개 계약을
복구합니다. 원래 함께 계획했던 wiring 단순화는 이미 적용됐으며, major
release라는 이유만으로 experimental 기능을 자동 GA로 올리지 않습니다.

| 영역 | 컨슈머 영향 |
|---|---|
| `concrete:` | 인자를 삭제하세요. 선언된 property type이 concrete storage와 existential storage를 결정합니다. |
| `@DIFeatureRoot` | `@SubContainer(featureRoot:)` 또는 `featureRoots:`로 교체하세요. |
| 선언 종류 | 5.0 container/component는 file scope 또는 비제네릭 nominal 안의 비제네릭 struct를 사용하세요. 지원하지 않는 선언 종류, local scope, 명시적인 `private` container에는 전용 진단이 발생합니다. 같은 파일에서 mount하려면 `fileprivate`를 사용하거나 private namespace 안에 default-access container를 두세요. |
| `@Provide` 선언 | 지원되는 `@DIContainer`의 고유한 unescaped 이름을 가진 직접적이고 평범한 stored instance `var`에 `@Provide`를 정확히 하나만 두세요. 중복 provider attribute나 property 이름, backtick-escaped 이름, `let`, computed/observed accessor, storage modifier, property wrapper, conditional/unknown attribute, setter access control, source에 직접 쓴 모든 property-level actor attribute(`@MainActor` 포함), standalone, 간접 nested 사용을 제거하세요. Actor 격리는 `@DIContainer(mainActor: true)`로 요청하고 `_InnoDIProvideAccessor`를 직접 붙이면 안 됩니다. |
| `@SubContainer` 선언 | 지원되는 parent `@DIContainer`의 unescaped 이름을 가진 직접적이고 평범한 stored instance `var`에 `@SubContainer`를 정확히 하나만 두세요. 완전한 child 선언을 `#if` 밖으로 옮기고 경쟁하는 wrapper와 storage/accessor modifier를 제거하며 `_InnoDISubContainerAccessor`를 직접 붙이지 마세요. |
| Provider 타입 | Opaque `some Protocol`은 existential `any Protocol`로, implicitly unwrapped `T!`는 명시적인 `T` 또는 `T?`로 바꾸세요. |
| 함수 값 `.input` | 생성 initializer 파라미터는 eager `T` 값을 유지하므로 `try` / `await` 인자 평가는 바뀌지 않습니다. 직접 표기한 non-optional function type은 자동 감지합니다. Typealias 뒤에 숨은 non-optional function type에는 literal `escaping: true`를 추가하세요. 이 옵션은 `.input` 밖에서 유효하지 않습니다. |
| 생성 source | `.shared`/`.transient` 멤버는 `factory:`, `asyncFactory:`, `Type.self`, property initializer 중 정확히 하나를 가져야 합니다. `.input`은 모두 없어야 하고 `with:`도 사용할 수 없습니다. |
| Sibling wiring | root `factory:`/`asyncFactory:` 클로저 리터럴의 고유한 unescaped 이름을 가진 파라미터 또는 `Type.self`와 `[\Self.config]`(또는 `[]`) 같은 canonical direct-member key path만 담은 literal 배열을 사용하세요. 일반, `Lazy<T>`, `Provider<T>` 파라미터 사이의 중복 effective 이름과 backtick-escaped dependency parameter 이름은 거부됩니다. 이름이 있는 container/module/typealias root, nested component, optional chaining, subscript, 계산된 원소는 거부됩니다. `with:`는 동기 provider만 지원합니다. 클로저가 아닌 factory와 property initializer는 sibling member를 읽을 수 없는 zero-edge source입니다. |
| Factory 효과 | async/throwing 효과를 명시하세요. `validateDAG: false`에서도 효과 호환성은 검증되며 `Type.self`/`with:`는 동기 전용입니다. |
| MainActor | `mainActor: true` component의 dependency conformer와 non-`Sendable` 생성 값의 생성·사용을 `@MainActor`에 두세요. actor 밖에서는 `MainActor.run` 안에서 생성하고 소비하고, direct `await`는 격리된 작업이 `Sendable` 결과를 반환할 때만 사용하세요. convenience initializer, `withOverrides`, child override, component mount의 override 적용 closure도 이제 `@MainActor`입니다. |
| Non-main-actor async `withOverrides` | 생성되는 `async` / `async throws` 메서드와 operation closure 타입은 `nonisolated(nonsending)`입니다. 호출자 actor executor를 유지하므로 임의의 non-`Sendable` container와 closure가 호출자 isolation 안에 머뭅니다. 동기 overload는 바뀌지 않습니다. |
| Validation | 동적 scope expression, conditional provider attribute, `#if` 안의 완전한 `@Provide` 또는 `@SubContainer` 멤버 선언을 지원되는 정적 형태로 바꾸세요. |
| 생성 이름 | `_storage_`, `_override_`, `_innoDI`, `_InnoDI`로 시작하는 direct container declaration, `InnoDI`라는 direct declaration, `Swift` 또는 `_Concurrency`라는 nested type/typealias, 그리고 `InnoDI`·`Swift`·`_Concurrency`라는 container, enclosing nominal, generic parameter 이름을 바꾸세요. 값 namespace의 `Swift`, `_Concurrency` 멤버는 계속 사용할 수 있습니다. `@DIEnvironmentBridge`는 target와 보이는 enclosing binder의 type namespace에서 `Swift`, `SwiftUI`, `InnoDISwiftUI`를 예약하고 struct/class/enum target만 지원하며, extension 대상·extension 안의 대상·executable code 안의 local 대상은 더 이상 지원하지 않습니다. 필수 target-scoped full-source preflight는 attached macro만으로 확인할 수 없는 sibling file, enclosing member, matching extension, import한 dependency target의 보이는 qualifier shadow와 direct-extension/local bridge target을 거부합니다. 해당 preflight 없이 컴파일하면 direct-extension과 local target에는 Swift의 compiler-owned 제한이 먼저 발생할 수 있습니다. 예전 구현 로컬 이름인 `_resolved_`, `_task_`, `_lazyCell_`, `_subBuildCell_`, `_lazySelf`는 다시 사용할 수 있습니다. 공개 initializer와 operation label은 바뀌지 않습니다. |
| 생성 peer 충돌 | Direct `@Provide`와 `@SubContainer` property는 두 역할 전체에서 고유한 이름을 사용하세요. 서로 다른 이름도 같은 hidden peer로 변환될 수 있습니다. 예를 들어 async `X`와 `task_X`, 또는 child `X`와 `sub_X`, `sub_apply_X`, `apply_X`가 충돌할 수 있습니다. `container.generated-symbol-collision`이 가리키는 두 선언 중 하나를 바꾸세요. 진단에는 정확한 생성 symbol과 최초 source claim이 표시됩니다. |
| Graph JSON | module-qualified ID와 명시적 target/root-pruning scope를 갖는 schema v2로 consumer를 옮기세요. |
| `@GenerateMock` | experimental 상태를 유지하며, 5.0이 migration 또는 GA freeze를 뜻하지 않습니다. |

Generated container 또는 bridge가 class이거나 class 안에 중첩되면 첫 inherited
type이 target-scoped source snapshot에서 해소되어야 합니다. Preflight는 상속된
qualifier shadow를 찾기 위해 source-visible superclass와 typealias chain을
따라갑니다. SDK 또는 binary에만 있는 declaration은 이 보수적인 syntactic index의
범위 밖이므로 해소되지 않거나 모호한 첫 inheritance와 동일하게 fail closed합니다.
이때 `generated-qualifier.inheritance-unverifiable`이 발생합니다. Chain을 source로
제공할 수 없다면 generated site를 struct/enum 또는 source-visible
adapter로 옮기세요. Bridge 생성에서는 상속된 type member `Swift`와 `SwiftUI`의
이름을 바꿔야 합니다. 상속된 `InnoDISwiftUI`는 안전하지만 직접 또는 enclosing
scope에 선언된 같은 이름은 계속 예약됩니다.

나머지 package를 compile하기 전에 공개 migration executable을 실행하세요.

```bash
swift run InnoDI-Migrate --root . --check
swift run InnoDI-Migrate --root . --report --output migration-report.json
swift run InnoDI-Migrate --root . --write
swift run InnoDI-Migrate --root . --check
```

안전하게 자동 변경할 파일이 있으면 `--check`는 파일마다 `MIGRATE` record를
출력하고 exit code `1`로 종료합니다. `--swiftui-import-access`를 준 `--write`
뒤의 마지막 `--check`에는 같은 선택을 넘기세요. `--report`는 동일한 read-only preflight를
실행한 뒤 deterministic schema-v1 JSON inventory를 표준 출력 또는 `--output`으로
지정한 경로에 atomic하게 기록합니다. 리포트에는 상대 경로, 안정적인 code, count,
status, diagnostic message만 포함하며 원본 또는 변환된 source 본문은 포함하지
않습니다. 각 change에는 그 파일을 바꾼 `rules`도 적힙니다. 예를 들어 7.0에서는
`migrate.parent-key-path`나 `migrate.swiftui-import`이며, `MIGRATE`와 `MIGRATED`
줄에도 같은 rule code가 출력됩니다. Exit code는 clean `0`, 변경 필요 `1`, 차단 `2`입니다. `--write`는 먼저
전체 source tree를 parse·preflight하고, 기존 UTF-8 BOM과 POSIX mode를 umask와
무관하게 보존합니다. 소유권이 모호한 attribute, 지원하지 않는 legacy argument,
parse error, source symlink, 동시에 일어난 source 변경은 exit code `2`로
fail-closed 처리되며, preflight 실패는 파일을 쓰지 않습니다. source symlink는
`.swift` link, 그리고 root 밖이나 `.build`·`.git`·`.swiftpm`, nested Git
repository 안을 가리키는 디렉터리 link입니다. framework의 `Versions/Current`처럼
scan이 이미 다루는 root 안 디렉터리를 가리키는 link는 따라가지 않으며, 그 뒤의
source는 실제 경로로 계획하고 기록합니다.

게시 시 원본과 staged 파일을 atomic exchange하고 기존 파일을 같은 디렉터리의
`.innodi-migrate-recovery-<name>-<UUID>` 경로에 남깁니다. 성공해도 `RECOVERY`
파일을 삭제하지 않으므로 editor의 기존 FD를 통한 늦은 저장도 복구할 수 있습니다.
editor를 닫고 두 파일을 검토한 뒤 불필요한 복사본만 삭제하세요. 이 복구 파일은
Swift 입력이나 다음 migration 대상이 아닙니다. 게시 중 충돌은 exit `2`와 복구
경로를 보고하며, source에는 tool 출력이 남을 수 있습니다. 다른 저장을 덮어쓸
수 있는 자동 복원은 하지 않으므로, 두 경로를 검토한 뒤 editor의 버전을 직접
복구하세요. 앞서 쓴 파일도 tool 출력과 일치할 때만 같은
교환 절차로 rollback합니다. Atomic exchange 미지원 파일시스템은 덮어쓰기
rename으로 대체하지 않고 실패합니다. ACL/xattr 보존이나 전체 파일시스템
트랜잭션은 보장하지 않습니다. Doctor schema v3도 성공한 apply의 복구 경로를
보고합니다.

소유권이 모호하면 먼저 attribute의 실제 owning module을 확인하세요.
InnoDI 소유 선언이라면 `@InnoDI.DIContainer`와 `@InnoDI.Provide`, 또는
`@InnoDI.SubContainer`와 `@InnoDISwiftUI.DIFeatureRoot`처럼 짝이 되는 macro
전체를 module-qualified 형태로 바꾼 뒤 다시 실행하세요. Scanner는 `.build`,
`.git`, `.swiftpm`, nested Git repository를 건너뜁니다. Nested repository도
바꿔야 한다면 해당 repository를 별도 `--root`로 지정하세요. `InnoDI-Doctor`도
plugin 검사와 그래프 검사에서 nested repository를 제외하고, 자체 `Package.swift`가
있는 nested package의 컨테이너는 그 package의 manifest로 검사합니다.
<doc:DiagnosticsGuide>는 모든 `migrate.*`·`doctor.*` 코드와 대처 방법을
나열합니다.

공개된 underscored `DIEnvironmentBridging` witness는 5.0에서 breaking rename이
적용됩니다. `_innodiEnvironmentBridgeModifier()`를
`_innoDIEnvironmentBridgeModifier()`로 바꾸세요. 예전 이름을 사용한 manual
conformance와 direct call을 모두 수정해야 합니다. Application code가 이 compiler
support requirement에 의존하지 않도록 `@DIEnvironmentBridge`와 공개
`.innodi(_:)` view API를 우선 사용하세요.

생성 conformance는 이제 protocol을
`InnoDISwiftUI.DIEnvironmentBridging`으로 표기합니다. 따라서 bridge target이나
보이는 type binder가 `InnoDISwiftUI`라는 이름이면 함께 바꿔야 합니다.

독립적인 `@DIEnvironmentBridge` target의 generated-name migration은 namespace를
구분합니다. `_InnoDIEnvironmentBridgeModifier`라는 direct nested nominal type,
protocol, typealias, static/class variable·function, enum case와
`_innoDIEnvironmentBridgeModifier`라는 direct instance variable 또는 parameter가
없는 instance function의 이름을 바꾸세요. Top-level `#if` branch에도 같은 규칙을
적용합니다. 대문자 이름의 instance value/function, 소문자 이름의 static/class
member와 parameter가 있는 overload, target·generic parameter 이름,
cross-namespace 선언, nested body 안의 선언은 bridge 합성과 충돌하지 않습니다.
Mapping은 direct `\EnvironmentValues.member` 또는
`\SwiftUI.EnvironmentValues.member`를 사용하세요. Alias, 다른 root, chain,
subscript는 더 이상 지원하지 않습니다. 다른 nominal 안에 중첩된 private target
또는 enclosing lookup component는 `fileprivate`나 default access로 바꾸세요.
File-scope private bridge target은 계속 지원합니다. `@DIContainer`도 붙은 target에는
container의 더 넓은 `_innoDI`·`_InnoDI` prefix 예약이 계속 적용됩니다. Generic
parameter pack을 선언한 target에서는 bridge를 떼고 일반 generic parameter 또는
non-generic adapter type을 사용하세요.

5.0에서는 component mounting marker를 isolation에 따라 분리합니다. 일반
component는 `InnoDI._InnoDIComponentMountable`에 계속 conform하고, container가
`mainActor: true`인 component는 대신
`InnoDI._InnoDIMainActorComponentMountable`에 conform합니다. Hierarchy root도
`InnoDI.DIHierarchyRootMarker`에 conform합니다. Module qualifier 때문에 consumer
module의 같은 이름 선언이 생성 conformance를 가로채지 못합니다. generic mounting
helper에는 `@MainActor` actor marker용 overload를 별도로 추가하고 override parameter를
`@MainActor (inout Component._InnoDIComponentOverrides) -> Void`로 선언하세요.
`_InnoDIComponentMountable`만 constraint로 사용하는 helper는 더 이상 main-actor
component를 받지 않습니다. non-`Sendable` mount 결과는 actor 밖으로 반환하지 말고
`@MainActor` caller나 `MainActor.run` block 안에서 계속 사용하세요.
Backtick으로 escape한 `@DIComponent` target은 unescaped Swift identifier로 이름을
바꿔 생성되는 `<Container>Dependencies` protocol 이름이 하나의 canonical spelling을
갖도록 하세요.

`mainActor: true`를 사용하지 않는 컨테이너의 비동기 `withOverrides` 작업은 호출자
isolation에 유지하세요. 생성되는 `async`와 `async throws` 메서드 및 operation
closure 타입은 `nonisolated(nonsending)`으로, container나 closure가 isolation
경계를 넘도록 요구하지 않고 호출자 actor executor를 유지합니다. 이 호출 경로를
위해 억지로 `Sendable`을 추가하지 마세요. 동기 overload는 바뀌지 않으며
`mainActor: true`의 모든 overload는 계속 `@MainActor`입니다.

5.0 채택 전에 class, actor, enum, protocol, extension 또는 generic
`@DIContainer` 선언과 함께 붙은 `@DIComponent`를 실질적으로 비제네릭인
struct 경계로 바꾸세요. 컨테이너 자체나 이를 감싸는 generic nominal 선언에
generic parameter나 generic `where` clause가 있으면 지원하지 않습니다.
런타임·타입별 상태는 명시적 protocol dependency나 `.input` 값으로 옮기세요.
extension 안에 중첩된 struct도 syntax-only macro가 대상의 generic 여부를
증명할 수 없으므로 file scope나 비제네릭 nominal로 이동해야 합니다. 함수,
closure, initializer, accessor, switch case, local block 같은 실행 스코프의
컨테이너는 해당 스코프의 generic 여부와 관계없이 file scope나 비제네릭
nominal 선언으로 옮기세요. generic 함수 안의 nested type이나
`@DIComponent` 같은 attached-extension macro를 함께 적용한 local container처럼
Swift 언어 자체가 허용하지 않는 위치에서는 Swift compiler 진단이 함께 나올
수 있습니다.
명시적인 `private` container는 같은 파일에서 mount할 경우 `fileprivate`로
바꾸거나, default access를 유지한 채 private namespace 안으로 옮기세요. 그래야
생성된 child-mount API가 sibling container에서 접근 불가능해지는 일을 막습니다.

모든 provider를 평범한 stored instance 변수로 옮기세요.

```swift
// 이전: observed/static/accessor-backed provider 선언은 지원하지 않습니다.
@Provide(.shared, factory: Service(), concrete: true)
static var service: Service {
    didSet { audit(service) }
}

// 이후
@Provide(.shared, factory: Service())
var service: Service
```

`_InnoDIProvideAccessor`를 직접 붙이지 마세요. 지원되는 provider member에 대해
컨테이너 매크로가 합성하는 내부 accessor 지원입니다.
프로퍼티마다 `@Provide` attribute는 하나만 남기고 모든 direct provider property와
root factory dependency parameter에 고유한 unescaped effective 이름을 사용하세요.
Direct `@Provide`와 `@SubContainer` property는 하나의 managed-member identity
namespace를 공유하므로 역할을 가로질러서도 이름이 고유해야 합니다. Source 이름이
서로 달라도 `container.generated-symbol-collision`이 같은 hidden peer를 가리키면
둘 중 하나의 이름을 바꾸세요. `@SubContainer` property 이름도 unescaped여야 하며 `#if` 밖의 직접적이고
평범한 stored instance variable에 정확히 한 번 선언해야 합니다.
`_InnoDISubContainerAccessor`를 직접 붙이지 마세요. Parent container가 소유합니다.
Compiler-support accessor와
다른 property wrapper를 의도적으로 위조해 함께 붙이면 안정적인 InnoDI misuse
진단과 함께 Swift 자체의 structural diagnostic도 발생할 수 있습니다.

Provider 선언에서 property wrapper, conditional/unknown attribute,
`private(set)` 같은 setter access modifier, source에 직접 쓴 모든 property-level
global-actor attribute를 제거하세요. 여기에는 `@MainActor`도 포함됩니다. Actor
격리는 대신 `@DIContainer(mainActor: true)`로 요청하세요. Provider 선언과
accessor에 InnoDI가 생성한 격리 attribute는 내부 compiler support입니다. 완전한
provider 멤버는 `#if` 밖으로 옮기고 factory 또는 주입 구현 내부에서 분기하세요.

생성 storage에 의존하기 전에 provider property type을 정규화하세요.

```swift
// 이전: opaque와 implicitly unwrapped provider type은 지원하지 않습니다.
@Provide(.shared, factory: LiveService())
var service: some ServiceProtocol

@Provide(.input)
var delegate: ServiceDelegate!

// 이후
@Provide(.shared, factory: LiveService())
var service: any ServiceProtocol

@Provide(.input)
var delegate: ServiceDelegate?

typealias Handler = @Sendable () -> Void

// 직접 함수 표기는 자동 감지하며, alias에는 명시적 opt-in이 필요합니다.
@Provide(.input, escaping: true)
var handler: Handler
```

Input initializer 파라미터는 계속 선언 타입의 eager 값입니다. 호출자는
`throwingValue: try makeValue()`와 `asyncValue: await makeValue()`를 그대로 전달할
수 있고, Swift가 initializer 호출 전에 식을 평가합니다. `escaping:`은 literal
Bool이어야 하며 non-optional function-valued `.input`에만 적용됩니다. 명백한
nonfunction/optional-function 형태는 `provide.escaping-nonfunction-type`, 다른
scope는 `provide.escaping-invalid-scope`를 받습니다. 매크로는 identifier/member
alias를 보수적으로 허용하므로 `escaping: true`를 붙인 alias가 실제 non-optional
function type으로 해석되지 않으면 Swift 자체 진단이 추가될 수 있습니다.

Edge를 바꾸기 전에 생성 source를 점검하세요. `.shared` 또는 `.transient` 멤버는
`factory:`, `asyncFactory:`, `Type.self`, property initializer 중 정확히 하나를
선언해야 합니다. `.input` 멤버는 모두 선언하지 않고 `with:`도 사용하지 않습니다.
네 source는 함께 더하는 설정이 아니라 서로 배타적인 대안입니다.

Sibling member에 의존하는 생성 source는 두 가지 명시적 edge 형태 중 하나로
바꾸세요.

```swift
@DIContainer
struct FeatureContainer {
    @Provide(.input)
    var apiClient: APIClient

    // 이전: sibling을 읽는 opaque zero-edge 표현식이므로 허용되지 않습니다.
    @Provide(.shared, factory: Repository(client: apiClient), concrete: true)
    var repository: Repository

    // 이후: root 클로저의 이름 있는 파라미터가 sibling edge를 선언합니다.
    @Provide(.shared, factory: { (apiClient: APIClient) in
        Repository(client: apiClient)
    })
    var migratedRepository: Repository
}
```

`Type.self`와 literal `with:` key-path 배열은 명시적 autowiring 형태로 계속
지원됩니다. 공개 파라미터가 `[AnyKeyPath]`이므로 각 항목은
`with: [\Self.apiClient]`처럼 정확히 canonical direct-member 표기
`\Self.member`를 사용해야 하며 `with: []`도 유효합니다. 이름이
있는 container, module-qualified, typealias root와 nested component, optional
chaining, subscript, 계산된 원소는 거부됩니다. 이 형태는 동기 생성 provider만
참조할 수 있습니다. 클로저가 아닌 `factory:` 표현식이나 property initializer는
opaque zero-edge source로만 허용되며, sibling wiring으로 오해되지 않도록 qualified
global/static 생성 symbol을 사용하세요.

효과는 edge에서 추론하지 않습니다. 이름 있는 root 파라미터나 `with:` key path가
async provider를 가리키면 `asyncFactory:`를 사용하고, provider가 throw할 수 있으면
클로저를 `async throws`로 선언하세요. `validateDAG: false`로 이 매트릭스를
우회할 수 없습니다. `Type.self`/`with:`는 더 엄격한 동기 전용 형태로 `async`나
`async throws` provider를 참조할 수 없습니다.

이 섹션의 안정된 진단, `InnoDI-Migrate` 명령, before/after 예제는 5.0
release candidate에 포함됩니다. Write mode 변경을 검토한 뒤 `--check`로
마무리해 해결되지 않았거나 지원하지 않는 site가 5.0 채택 전에 fail closed로
중단되는지 확인하세요.

---

## 3.x → 4.0

자세한 내용은 [`CHANGELOG.md` § 4.0.0](https://github.com/InnoSquadCorp/InnoDI/blob/main/CHANGELOG.md#400)
을 참고하세요. 영향이 큰 항목은 다음과 같습니다.

- 당시의 새 `@SubContainer` wiring 매트릭스: `with:` / `withNames:` /
  `bindings:` 와 implicit 형태. 현재 릴리스는 `with:` / `bindings:`만
  받습니다. 멤버마다 정확히 하나의 spelling을 선택하세요 (validator가
  conflict를 진단합니다).
- `Lazy<T>`와 `Provider<T>`는 의도적으로 non-`Sendable` deferred
  handle이며 컨테이너의 원본 isolation 도메인에 머물러야 합니다.
- 이전에 공개되어 있던 `_LazyCell<T>` 런타임 헬퍼는 제거됐습니다.
  매크로는 이제 합성된 initializer 안에 로컬 `_InnoDIDeferredCell<T>`를
  emit합니다. downstream 코드는 어느 심볼에도 의존해서는 안 됩니다.
- 4.x에서는 `_storage_`, `_override_sub_`, `_innoDISubBuild_`,
  `_innoDIUnresolvedDependency`, `_subBuildCell_`, `_lazyCell_`,
  `_lazySelfForSub`로 시작하는 컨테이너 멤버 이름을
  `container.reserved-name-prefix`로 거부했습니다. 5.0의 canonical generated
  prefix는 `_storage_`, `_override_`, `_innoDI`, `_InnoDI`이므로 앞의 네 예시는
  더 넓은 prefix 규칙으로 계속 예약됩니다. 그 namespace 밖의 예전 로컬
  spelling인 `_subBuildCell_`, `_lazyCell_`, `_lazySelfForSub`, `_resolved_`,
  `_task_`는 다시 사용할 수 있습니다.

---

## 2.x → 3.x

Validation 강화만 있고 공개 API churn은 없습니다. 3.x 프로젝트가 이미
경고 없이 validator를 통과하고 있다면, 2.x에서 업그레이드할 때 코드 변경은
필요 없습니다 — 더 엄격해진 validator가 노출하는 진단만 처리하면 됩니다.

---

## 1.x → 2.x

가장 오래된 아카이브 마이그레이션입니다. 당시 노트는 `RELEASING.md`의 git
history를 참고하세요. 아직 1.x를 쓰고 있다면, 점진적 업그레이드보다 한
번에 4.1까지 올리는 경로를 권장합니다 — 4.1의 진단 surface가 1.x나 2.x
보다 훨씬 풍부합니다.

---

## 함께 보기

- <doc:lock-safety> — 파일시스템 안전 정책과 lock-timeout 진단 레퍼런스.
- <doc:DiagnosticsGuide> — 모든 진단 ID와 원인/조치.
- <doc:Validation> — 전체 validation 파이프라인과 각 진단이 어디서
  발생하는지.
