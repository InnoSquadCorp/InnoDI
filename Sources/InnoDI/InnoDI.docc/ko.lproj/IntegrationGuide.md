# 통합 가이드

InnoDI는 generated Swift source와 build-time validation을 함께 쓰는 도구입니다.
대부분의 도구는 macro output을 compiler-generated implementation detail로 보고,
사용자가 작성한 container 선언을 리뷰 표면으로 유지할 때 가장 잘 동작합니다.

## Periphery

- hand-written source glob 대신 generated build setting을 기준으로 Periphery를 실행해
  macro-expanded member가 compiler에 보이도록 합니다.
- `@DIContainer`, `@Provide`, `@SubContainer`, generated override entry point가
  reflection-free wiring에서만 호출된다면 테스트, sample app, explicit retention rule로
  reachable하게 유지합니다.
- generated-member noise는 전체 모듈을 ignore하기보다 container type이나 public entry point를
  retain하는 방식으로 줄이는 편이 좋습니다.

## SwiftLint

- 사용자가 작성한 source는 일반적인 방식으로 lint합니다.
- macro-expanded output을 hand-written code처럼 lint하지 않습니다.
- generated interface artifact를 검사하는 설정이라면 InnoDI reserved generated prefix를
  제외합니다: `_storage_`, `_override_`, `_innoDI`, `_InnoDI`.

## SwiftFormat

- 직접 작성한 container declaration을 formatting 대상으로 둡니다.
- consumer project에서 macro expansion snapshot에 별도 formatting pass를 요구하지 않습니다.
- attribute와 factory closure는 declaration site에서 읽기 쉽게 유지합니다. 그 source가
  reviewer가 확인해야 할 표면입니다.

## 매크로 생성 멤버

InnoDI는 container declaration에서 initializer, storage, override, helper closure를
생성합니다. generated member는 compiled API surface의 일부로 취급하되, 수동 dependency는
source container에 명시적으로 남깁니다.

도구가 generated symbol을 보고하면, actionable 여부를 판단하기 전에 가장 가까운
`@DIContainer`, `@Provide`, `@SubContainer` 선언으로 매핑합니다.

## 빌드 플러그인

container 또는 standalone `@DIEnvironmentBridge`를 선언하는 각 target에
`InnoDIDAGValidationPlugin`을 붙입니다. attached macro는 sibling extension, 모든
enclosing declaration, 같은 target의 다른 source를 검사할 수 없으므로 이는 5.0
정확성 계약의 필수 구성입니다. target-scoped full-source pass는 같은 파일과
다른 파일 extension의 matching custom initializer, enclosing 또는 같은 target의
generated qualifier shadow, 현재 target에서 보이는 imported dependency target의
`public` 또는 `package` qualifier shadow, bridge의 direct-extension attachment와
standalone local target을 Swift compile 전에 차단합니다.

5.1부터 이 package plugin은 `XcodeBuildToolPlugin`도 지원합니다. 네이티브 Xcode
project 또는 Tuist가 생성한 project의 모든 container target에 직접 연결하세요.
Tuist workspace에서는 workspace root를 찾고 하나의 production-source snapshot을
만들어 교차 project container 참조를 source-level validation에 포함합니다.

네이티브 Xcode project와 `Workspace.swift`·`Tuist.swift`를 함께 두지 않은 Tuist
project에서는 각 target의 검증이 그 target 자신의 source만 봅니다. Xcode plugin
API가 target dependency를 알려 주지 않기 때문입니다. Xcode 27.2에서
`XcodeTarget.dependencies`는 Target Dependencies에 명시한 target, link만 한
framework, Swift package product 모두에 대해 비어 있으며, 빌드가 project를
지정하든 workspace를 지정하든 같습니다. 그래서 target이 다른 target이나 package의
컨테이너를 가리키면 아무것으로도 해석되지 않습니다. `@SubContainer`나
`@SubContainerFactory` child, `…Container`를 가리키는 `Lazy`·`Provider` 인자,
property 타입의 컨테이너를 만드는 factory 호출은
`graph.unresolved-container-reference`로 빌드가 실패하고, 다른 target의
component를 mount하는 root는 `hierarchy.unresolved-child-reference`로
실패합니다. target 안의 참조는 영향을 받지 않습니다. 다른 target의 선언을 읽는
나머지 검사도 그 선언을 보지 못합니다. generated-qualifier shadow 검사는 다른
target에 선언된 shadow를 컴파일러에 맡기고, 다른 target이 선언한 superclass를 둔
class 안의
generated site는 `generated-qualifier.inheritance-unverifiable`로 fail
closed합니다. 다음 중 하나를 고르세요.

- 두 컨테이너를 모두 Swift package target에 선언하고, mount하는 쪽은 다른 쪽에
  의존하는 target에 두세요. package의 검증은 Xcode가 package를 빌드할 때도 그
  dependency를 읽으며, app target은 mount하는 컨테이너를 사용합니다.
- Tuist project라면 `Tuist.swift` 옆에 `Workspace.swift`를 추가하세요. 아래에서
  설명하는 Tuist fallback이 workspace 전체를 하나의 snapshot으로 검증합니다.
- mount하는 컨테이너에 `@DIContainer(validateDAG: false)`를 쓰세요. 실패하는
  참조를 포함한 그 컨테이너의 참조가 plugin과 `InnoDI-DependencyGraph`의 DAG
  검증에서 모두 빠지므로, child 타입은 컴파일러만 검사합니다.
  <doc:DAGValidation>을 보세요. hierarchy validation은 root와 root가 mount하는
  모든 컨테이너를 계속 검사하므로, 이 방법은 root의 hierarchy에 속한 컨테이너에는
  도움이 되지 않습니다.

Xcode plugin API는 Tuist의 전체 교차 project target dependency topology를 제공하지
않습니다. 따라서 Tuist fallback은 full source DAG와 declaration contract를 검증하지만,
정확한 target graph에 의존하는 module-edge hierarchy 규칙은 topology-aware SwiftPM
또는 CI 검증이 추가로 필요합니다. snapshot에는 workspace의 모든 `Project.swift`도
들어갑니다. coordinator는 이 파일로 각 소스를 선언한 Tuist module을 알아내며,
이 파일을 소스로 검증하지는 않습니다. 이 파일을 고치면 캐시된 결과는 무효가
됩니다. 그래서 두 feature에 각각 internal `SessionContainer`를 두는 것처럼 서로
다른 Tuist module에 같은 이름의 컨테이너가 있으면 둘 다 받아들이고, 각 module의
참조는 자기 module의 컨테이너로 해석합니다. 다른 module에서 쓴 참조는 그 파일의
import나 `FeatureA.SessionContainer` 같은 module 한정자를 따릅니다. 소스는 문자열
literal로 쓴 `sources:` 인자에 그 소스를 나열한 target이 정확히 하나일 때만
module을 얻습니다. helper 함수로 만든 target, `excluding:`을 쓴 glob, `sources:`가
없는 target은 아무 소스에도 module을 정하지 않으며, module이 없는 소스에 같은
이름의 컨테이너가 있으면 빌드는 여전히 `graph.duplicate-semantic-identity`로
실패합니다. 그런 컨테이너에는 각각 다른 이름을 붙이세요. hierarchy validation도
같은 module을 씁니다. 같은 이름의 child가 여럿이면 `@SubContainer`는 parent 자신의
module을 먼저, 그다음 parent 파일이 import하는 module을 찾아가며, module 한정자는
그 module의 컨테이너를 고릅니다. component는 자기 module이나 `import` 선언을 따라
그 module에 닿는 module에 있는 root가 그 component를 mount할 수 있을 때만
`hierarchy.orphan-component`로 보고됩니다. module이 없는 component나 root는 여전히
모든 root에 대해 검사합니다. Xcode command는 plugin work directory 안에서
configuration, effective platform, SDK platform마다 주석만 있는 output 하나를
선언합니다. Swift target은 `_InnoDIDAGValidation.generated.swift`, Clang target은
`_InnoDIDAGValidation.generated.h`입니다. 따라서 multi-destination variant끼리
충돌하지 않습니다. 변경 없는 빌드에서도 Xcode가 validation을 schedule할 수 있으며,
이때 coordinator는 캐시된 결과를 재사용합니다. <doc:Validation>을 참고하세요.

Class bridge 또는 class 안에 중첩된 container/bridge는 첫 inherited type을
잠재적인 superclass로 따라갑니다. 따라가는 모든 class와 typealias는 workspace
snapshot에서 source-visible해야 합니다. SDK·binary에만 있거나 해소되지 않거나
모호한 첫 inherited type은 `generated-qualifier.inheritance-unverifiable`로
거부됩니다. 외부 hierarchy를 index할 수 없다면 struct/enum 또는 source-visible
adapter를 사용하세요. Syntax-only index는 bridge 생성에 쓰이는 상속된 `Swift`와
`SwiftUI` type member를 보수적으로 거부하지만 상속된 `InnoDISwiftUI` member는
허용합니다. 직접 또는 enclosing scope의 `InnoDISwiftUI` declaration은 계속
예약됩니다.

plugin은 이제 build coordinator를 통해 DAG validator를 in-process로 실행합니다.
standalone `InnoDI-DependencyGraph` executable은 local inspection과 CI artifact
용도로 계속 사용할 수 있습니다.

Derived data가 network volume에 있을 때는 local SwiftPM scratch path를 사용합니다.
scratch path는 local disk에 있고 writable해야 하며, `/tmp`는 OS와 CI 환경에 맞는 local
temporary directory로 바꿔야 할 수 있습니다.

```sh
swift build --scratch-path /tmp/innodi-cache
```

filesystem 분류와 lock recovery는 <doc:lock-safety>를 참고하세요.
