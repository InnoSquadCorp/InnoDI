# Validation

InnoDI는 의존성 정의를 여러 단계에서 검증합니다.

## Read This Next

권장 읽기 순서:

1. `README.ko.md`
2. 이 문서
3. <doc:PolicyBoundaries>
4. <doc:ModuleWideInitDetection>

## Macro Validation

매크로 검증은 다음을 확인합니다.

- 스코프 규칙
- `@Provide`의 직접적이고 평범한 stored instance `var` 배치
- missing factory
- declaration-order availability
- local dependency cycle
- strict name-based resolution
- 명시적 sibling edge의 효과 호환성
- invalid user-defined `init`
- async factory validity

명시적 sibling edge는 root `factory:`/`asyncFactory:` 클로저 리터럴의 이름 있는
파라미터 또는 `Type.self`와 literal `with:` key path에서만 만들어집니다. 클로저가
아닌 factory와 property initializer는 opaque한 zero-edge source이며 sibling
member를 참조할 수 없습니다.

`validateDAG: false`는 선언 검증이나 명시적 edge의 효과 호환성 검증을 끄지
않습니다. global DAG와 로컬 graph-derived 가용성 검사만 건너뜁니다. 로컬
소유권 순환은 항상 거부됩니다. `Lazy`나 `Provider`를 통하는 순환도 예외가
아닙니다.

## Build Validation

coordinated build pipeline은 다음을 추가합니다.

1. cross-file custom `init` validation
2. semantic container reference check
3. component/root `@DIContainerRole` hierarchy validation
4. DAG validation
5. metrics / summary artifact emission

plugin은 빌드하는 target과 그 target이 의존하는 모든 target의 snapshot을
검증합니다. 네이티브 Xcode project에서는 Xcode가 plugin에 target dependency를
알려 주지 않으므로 이 snapshot에 빌드하는 target만 들어 있습니다.
<doc:IntegrationGuide>를 보세요. hierarchy validation은 child reference와 input type을 그것을 선언한
target 기준으로 해석합니다. `Cart` 같은 부분 표기는 그 target 자신의 nested
`Checkout.Cart`에 닿지만, 다른 target의 선언에는 작성된 경로나 module-qualified
경로로만 닿습니다. 따라서 dependency에 있는 nested `Shop.Cart`나
`Client.Config`는 bare `Cart`나 `Config`에 대응하지 않습니다. component는
snapshot에 그 component의 target이나 그 target에 의존하는 target에 선언된
root-role 컨테이너가 있을 때만 `hierarchy.orphan-component`로 보고됩니다.
dependency의 root는 빌드하는 target의 component를 mount할 수 없으며, 그
component의 parent는 그것을 mount하는 target을 빌드할 때 검증됩니다. workspace
root(`--root`)를 받은 coordinator 실행은 이 해석에 workspace 전체를 하나의
scope로 쓰고, 모든 component를 모든 root에 대해 검사합니다. 이 실행은
`Feature.ChildContainer` 같은 module-qualified child type을
`InnoDI-DependencyGraph --root`와 같은 방식으로 읽습니다. 작성된 그대로는
아무것도 가리키지 않고, 첫 component가 workspace의 어떤 type이나 typealias
이름도 아니며, 나머지가 컨테이너를 가리킬 때만 그렇게 읽습니다. 그런
컨테이너가 둘이면 모호합니다. 이 실행은 건너뛴 Swift source link, 즉 root
밖으로 이어지거나 대상이 없는 link도 하나마다 validation summary에
`workspace.skipped-source-link` 경고로 기록합니다. 이 경고는 실행을 실패시키지
않으며, 그런 link를 추가하거나 지우거나 대상을 바꾸면 다시 검증합니다.

빌드 plugin의 소스 manifest는 package 내부 디렉터리의 symlink를 포함해
선언된 소스의 package-relative 경로를 유지합니다. symlink는 해당 package
내부로 해석되어야 하며, 서로 다른 선언 경로가 같은 실제 파일을 소유할 수는
없습니다. package 외부로 향하는 symlink는 declared source로 지원하지
않습니다.

컨테이너 참조는 Swift의 이름 해석과 같이, 참조를 쓴 파일의 import와 같은
target의 어느 파일에 있든 모든 `@_exported import`로 해석됩니다. target의 다른
파일에 있는 일반 `import`는 포함되지 않습니다.

manifest는 컨테이너를 target과 선언 경로로 식별하므로, 경로가 같은 두 선언은
보통 `graph.duplicate-semantic-identity`로 실패합니다. Swift는 어느 파일에서도 두
선언을 함께 볼 수 없을 때 이런 두 선언을 받아들입니다. 선언 자신이나 감싸는
타입이 `private` 또는 `fileprivate`이고 두 선언이 서로 다른 파일에 있는 경우,
또는 Xcode plugin의 Tuist fallback에서 두 선언이 서로 다른 Tuist module에 속하는
경우입니다(<doc:IntegrationGuide> 참고). 분석도 이 둘을 받아들이며, 각 선언은
`--root`가 쓰는 형태처럼 파일 이름을 담은 identity
`<target>::<relative path>#<declaration path>`를 받습니다. 다른 컨테이너는 모두
`<target>::<declaration path>`를 그대로 유지합니다. 참조는 자기 파일의
file-private 동명 선언을 우선하고, 다른 파일의 file-private 선언에는 닿지
않습니다. Tuist fallback에서는 자기 module의 동명 선언을 우선하고, 그다음 파일이
import한 module의 선언을 따릅니다. 한 module의 `internal` 선언 둘이나
`fileprivate` 선언과 `internal` 선언처럼 Swift가 거부하는 같은 이름의 두
컨테이너는 여전히 실패합니다. 빌드 시점 hierarchy validation도 `@SubContainer`
child를 같은 file-private 규칙으로 읽으므로, 두 component가 file-private이면 한
파일의 root와 component가 다른 파일의 root·component와 같은 이름을 써도 됩니다.

## Global DAG Validation

Global graph 검증에는 CLI를 사용하세요.

```bash
swift run InnoDI-DependencyGraph --root . --validate-dag
```

`--root` 입력은 디렉터리 아래의 모든 `.swift` 파일을 분석하며 다음은 건너뜁니다.

- 이름이 `.`으로 시작하는 모든 최상위 디렉터리(`.build`, `.git`, `.swiftpm` 등)
- 깊이와 관계없이 이름이 `.build`, `Derived`, `DerivedData`,
  `SourcePackages`, `.tuist`, `.git`, `Pods`, `Carthage`, `.swiftpm`인
  디렉터리와 모든 `Tuist/Dependencies` 디렉터리. `DerivedData`와
  `SourcePackages`는 저장소 안에 둔 Xcode derived data와 package checkout을
  가리킵니다.
- 모든 `*.xcodeproj`, `*.xcworkspace` 번들

모든 경로는 먼저 symbolic link를 따라 해석됩니다. root 안의 link로 도달한
파일은 실제 경로로 한 번만 분석하며, 그 경로가 건너뛰는 디렉터리 안에 있으면
건너뜁니다. root 밖으로 해석되거나 대상이 존재하지 않는 `.swift` link는
분석하지 않습니다. CLI와 `InnoDI-DeferredAliasScan`은 `/tmp`를 포함해 어떤
root에서든 그 link를 stderr의 `warning:` 줄에 표시하고 출력과 exit code는
바꾸지 않습니다. link된 디렉터리 안으로는 내려가지 않습니다.

### 컨테이너 간 edge

sibling edge와 마찬가지로 컨테이너 사이의 edge도 문법에서 읽습니다. 그래프는
아래 표기에서만 부모 컨테이너에서 자식 컨테이너로 가는 edge를 기록합니다. 각
행은 입력별로 기록되는 edge 종류를 JSON `kind` 필드의 이름으로 보여 주며,
기록하지 않으면 `none`입니다.

| 부모 컨테이너의 표기 | `--root` | `--analysis-manifest` |
|---|---|---|
| `@SubContainer var child: ChildContainer` | `ownership` | `ownership` |
| `@SubContainer var child: Feature.ChildContainer` | `ownership` | `ownership` |
| `@SubContainerFactory(ChildContainer.self, bindings: ...)` | `assistedFactoryOwnership` | `assistedFactoryOwnership` |
| `@Provide(.shared, ChildContainer.self, with: [...])` | `none` | `none` |
| `factory: { ... ChildContainer(...) }` | `hard` | `hard` |
| `factory: { ... ChildContainer.init(...) }` | `hard` | `hard` |
| `factory: { ... -> ChildContainer in .init(...) }` | `none` | `none` |
| `factory: { ... Feature.ChildContainer(...) }` | `none` | `hard` |
| `factory: { ... Feature.ChildContainer(...) }` on `var child: Feature.ChildContainer` | `hard` | `hard` |
| `factory: ChildContainer(...)` | `hard` | `hard` |
| `factory: Wrapper(child: ChildContainer(...))` | `hard` | `hard` |
| `factory: ChildContainer.make()` | `none` | `none` |
| `var child: ChildContainer = ChildContainer(...)` | `none` | `none` |
| `factory: { (child: Lazy<ChildContainer>) in ... }` | `soft` | `soft` |
| `factory: { (child: Lazy<Feature.ChildContainer>) in ... }` | `soft` | `soft` |
| `factory: { (child: Provider<ChildContainer>) in ... }` | `provider` | `provider` |
| `var child: ChildContainer { ChildContainer(...) }` | `none` | `none` |

`hard` edge는 `@Provide` 인자 안 어디서든, closure 안이든 아니든, 자식 타입
이름을 부르는 호출(`ChildContainer(...)` 또는 `ChildContainer.init(...)`)에서
생깁니다. `asyncFactory:`, `.transient`, on-demand provider도 같은 행을
따릅니다. `--root`에는 module 이름이 없습니다. 그래서 해석하지 못하면
`graph.unresolved-container-reference`로 보고할 참조에서만 첫 구성 요소를
module로 읽습니다. 그런 참조는 `@SubContainer`나 `@SubContainerFactory`의 자식
타입, 타입이 `Container`로 끝나는 `Lazy`나 `Provider` 인자, 그리고 같은 표기로
선언되고 `Container`로 끝나는 property의 호출입니다. 첫 구성 요소는 workspace의
어떤 타입이나 typealias 이름과도 같지 않아야 하고, 나머지는 컨테이너가 선언된
경로와 같아야 합니다. 맞는 컨테이너가 여럿이면 참조는
`graph.ambiguous-container-reference`를 보고합니다. 그 밖의 module 한정 호출은
`--analysis-manifest`에서만 edge를 기록합니다. `--root`는 이런 호출에 아무것도
기록하지 않으며, 한정자를 module로 읽으면 지금 검증을 통과하는 그래프에 edge가
늘어납니다. 한정자가 root 밖의 module을 가리킬 때 root 안의 같은 이름 컨테이너로
가는 edge도 그중 하나입니다. `with:`를 쓴 `Type.self`, property
initializer, 암시적 `.init(...)`, static factory method, 그리고 computed
property나 method처럼 `@Provide` attribute 밖의 코드는 edge 없이 자식을
생성합니다. cycle 검출, `--why`, `--dependents`, root 도달성은 이런 생성을 보지
못합니다. 다른 edge가 자식에 닿지 않으면 `--unused`가 그 자식을 나열하고
`--root-pruning roots`는 그 자식을 뺍니다. 그래프가 자식을 소유해야 한다면
`@SubContainer`나 `@SubContainerFactory`로 mount하세요.

`@Provide` 인자에서 `ChildContainer(...)`를 호출하는 행은 자식이 다른 module에
선언된 경우에만 컴파일됩니다. 부모와 같은 module에서는 Swift가 이런 호출에
`'ChildContainer' cannot be constructed because it has no accessible
initializers`를 보고합니다. 대신 쓸 표기는 <doc:Provide>에 있습니다.

`validateDAG: false` 컨테이너는 global DAG validation에서 제외되지만, 지원하지
않는 provider 선언과 명시적 sibling edge의 효과 불일치는 여전히 compile-time
진단 대상입니다.

## Artifacts

build validation은 다음 산출물을 생성합니다.

- `validation-metrics.json`
- `validation-summary.md`
- `dag-validation-metrics.json`
- `dag-validation-summary.md`

이 산출물은 `RELEASING.md`에 문서화된 릴리즈 계약의 일부입니다.
산출물은 plugin work directory와 그 안의 validation-state 디렉터리에 남으며,
plugin이 target resource로 선언하지 않습니다. Swift target은 컴파일 전에
검증이 실행되도록 주석만 있는 generated Swift 파일만 output으로 선언합니다.
SwiftPM Clang target에는 Swift 소스가 추가되지 않도록 output 없는 command를
사용합니다. SwiftPM에서 output 없는 command를 실행하려면 tools version
6.0 이상이 필요합니다.

7.0.2에 포함된 native Xcode adapter는 plugin work directory 안에서 configuration,
effective platform, SDK platform별로 output을 분리합니다. output 누락 경고와
iOS/watchOS 출력 충돌을 해결하며, Swift target에는 주석만 있는 Swift input을,
Clang target에는 주석만 있는 header를 선언합니다. 변경 없는 빌드에서도 Xcode가
gate를 실행할 수 있지만, coordinator는 검증 캐시를 재사용하고 내용이 같은
generated input의 timestamp를 보존합니다. 소스나 manifest가 바뀌면 검증이
무효화됩니다. 7.0.1 Xcode adapter는 output 없는 gate를 사용했습니다.

plugin은 문서화된 coordinator 환경 변수만 전달합니다.
`INNODI_LOCK_TIMEOUT`, `INNODI_STALE_LOCK_AGE`, `INNODI_ALLOW_UNSAFE_LOCK`,
`INNODI_VALIDATION_VERBOSE`, `INNODI_VALIDATION_DEBUG`를 빌드를 시작하는
환경에 설정하세요. 값 검증과 기본값은 coordinator가 그대로 처리하며, 운영자의
명시적 opt-in이 없으면 안전하지 않은 파일시스템을 거부합니다.
자세한 내용은 <doc:lock-safety>를 참고하세요.

## See Also

- <doc:DIContainer>
- <doc:Provide>
- <doc:PolicyBoundaries>
- <doc:ModuleWideInitDetection>
