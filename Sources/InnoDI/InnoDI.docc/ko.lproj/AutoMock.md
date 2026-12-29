# 자동 mock 생성

`@GenerateMock`(RFC 0001)은 protocol의 호출을 기록하는 mock peer를 합성해,
테스트가 mock 본문을 손으로 쓰지 않고 기존 `Overrides` builder에 끼워 넣을 수
있게 합니다. 이 attribute는 InnoDI 7.1.0부터 정식(GA)으로 제공되며, 생성되는
형태에도 semantic versioning이 적용됩니다.

## 사용법

테스트 또는 preview-support target에 `InnoDITesting` product를 추가하고
아래 validation helper를 사용하기 위해 import하세요. 이 모듈은 `@GenerateMock`을
포함한 `InnoDI`를 re-export합니다. Production target에는 테스트 지원 product를
추가하지 마세요.

protocol 선언에 `@GenerateMock`을 직접 붙이세요.

```swift
import InnoDITesting

@GenerateMock
protocol UserService {
    var prefix: String { get set }
    func fetch(id: String) async throws -> String
    func reset()
}
```

매크로는 protocol 옆에 peer mock class를 생성합니다. 생성된 class는 그
protocol을 따릅니다. 테스트는 mock을 만들고, stub을 채운 뒤, 기록된 호출을
읽습니다.

```swift
let mock = UserServiceMock()
mock.prefix = "test"
mock.fetchResult = .success("hello")
try DIStubValidation.requireAllStubbed(mock.missingStubSelectors)

let value = try await mock.fetch(id: "42")
#expect(value == "hello")
#expect(mock.fetchCalls.last?.id == "42")

mock.reset()
#expect(mock.resetCalls.count == 1)

let completed = mock.innoDIReset(.calls)
#expect(completed.generation == 0)
#expect(completed.recordedCallCounts["reset"] == 1)
```

## 생성되는 형태

지원하는 protocol 멤버마다 매크로는 다음을 생성합니다.

* **`var prop: T { get set }`** — private optional stub storage가 뒷받침하는,
  타입이 정확한 computed `var prop: T`. 읽기 전에 채우세요.
* **`func name(args)`(동기, non-throwing)** — 인자를 담는 `struct NameCall`,
  `private(set) var nameCalls: [NameCall]` 목록, optional
  `var nameReturnValue: ReturnType?` slot, 그리고 `nameCalls`에 호출을
  추가하고 stub을 꺼내는 conforming 메서드. requirement가 이미 `NameCall`이라는
  타입을 쓰고 있으면, 그 타입이 mock 안에서도 같은 뜻을 유지하도록 호출 기록은
  `NameCall2`(또는 다음 빈 suffix)가 됩니다.
* **`func name(args) async`** — 동기 경우와 같지만 생성된 메서드에 `async`
  효과가 붙습니다.
* **`func name(args) throws -> T`** — optional 반환 slot을
  `var nameResult: Result<T, Error> = .failure(...)`로 바꿔, 테스트가 한 번의
  대입으로 `.success(value)`와 `.failure(error)` 중에서 고르게 합니다. 기본
  실패는 stub되지 않은 selector 이름을 출력하는 중첩 `_InnoDIMockNotStubbed`
  오류입니다. 생성 코드는 타입이 없는 오류를 `_InnoDIMockError`로, slot의
  결과 타입을 `_InnoDIMockResult`로 표기합니다. 둘은 InnoDI가 예약한 `Error`와
  `Result`의 별칭이므로, protocol 옆에 있는 `Error`, `Result`, `Swift`라는
  타입이나 import한 모듈이 선언한 `Result`가 이를 가로채지 못합니다. slot의
  타입은 여전히 `Result<T, any Error>`입니다.
* **`func name(args) throws`(Void 반환)** — 값이 설정되면 생성된 본문이 다시
  던지는 `var nameThrownError: Error?` hook 하나를 추가합니다. 성공 동작을
  설정했다고 표시하려면 `nil`을 명시적으로 대입하세요.
* **`func name(args) async throws -> T`** — 두 경우를 합칩니다.
* **`func name(args) throws(Failure) -> T`** — typed error를
  `Result<T, Failure>?`에 보존합니다. 매크로가 임의의 `Failure`를 만들어 낼 수
  없으므로, 동작을 실행하기 전에 `missingStubSelectors`를 검증하세요.
  매크로는 이 절을 구문으로 읽으므로, 공백을 둔 `throws (Failure)`, 여러 줄로
  나눈 절, 안에 주석이 있는 절은 모두 같은 requirement이며 witness는
  `throws(Failure)`로 표기합니다. `throws(any Error)`는 typed slot
  `Result<T, any Error>?`를 유지합니다. `Never`나 `Swift.Never`로 쓴 실패
  타입은 던질 수 없으므로 witness는 저장된 결과를 `try` 없이 반환합니다.
  `Never`의 typealias는 다른 타입과 구별되지 않으므로, 이때 Swift는 확장 코드
  안의 `try`에 경고를 냅니다.
* **requirement attribute** — witness는 함수 requirement의
  `@discardableResult`, `@preconcurrency`, `@_disfavoredOverload`를 그대로
  붙입니다. 그래서 mock을 호출해도 사용하지 않은 결과에 경고가 나지 않고,
  `Sendable`이 아닌 값의 capture는 protocol을 통한 호출과 같은 심각도로
  보고되며, protocol의 overload가 모호하지 않은 곳에서는 mock 호출도 모호하지
  않습니다. `Void` requirement의 `@discardableResult`는 Swift가 이미 그
  requirement에 경고를 내므로 붙이지 않습니다. deprecation, 이름 변경,
  `noasync`도 붙이지 않습니다. 테스트는 이 진단 없이 mock을 직접 호출할 수
  있고, protocol을 통한 호출에는 그대로 진단이 남습니다. actor 격리와 platform
  availability는 아래 규칙을 따릅니다.
* **overload된 함수** — helper 이름에 selector label과 파라미터 타입 stem이
  들어가므로 `fetch(id:)`와 `fetch(page:)`가 충돌하지 않습니다.
* **제네릭 함수** — 생성된 메서드는 generic 절을 보존하고, 지워진
  `([Any]) -> Any` handler를 저장하며, 필요하면 `async` / `throws` 효과도
  맞춥니다. 테스트는 호출 경계에서 generic 반환 타입으로 cast합니다. generic
  typed-throws requirement는 handler를 지우면 선언된 실패 타입이 사라지므로
  여전히 지원하지 않습니다.
  handler에는 호출자가 전달한 인자가 선언 순서대로 들어갑니다. variadic
  파라미터는 값 배열 하나로 전달됩니다. 각 호출이 요구한 타입의 값을 반환해야
  하며, 다른 타입을 반환하면 cast precondition이 실패합니다. 반환 타입이
  `Any`라고 해서 임의의 generic 반환 타입을 보장할 수 있는 것은 아닙니다.
  `Sendable` protocol의 generic requirement와 parameter pack(`each T`)이 있는
  requirement는 거부합니다.
* **`mutating` requirement** — 생성된 `final class` mock으로 지원하며, 합성된
  메서드에 `mutating`을 붙일 필요가 없습니다.
* **접근 수준** — `private`와 `fileprivate` protocol의 mock은 그 좁은 접근
  수준을 물려받아 생성된 conformance가 유효하게 남습니다. internal, package,
  public protocol의 mock은 internal이므로, 매크로를 붙여도 패키지의 public
  API가 넓어지지 않습니다.
* **escaping 클로저 인자** — property에 담을 수 있는 함수 타입으로 기록합니다
  (호출 기록 필드에서는 `@escaping` / `@autoclosure`를 빼고, conforming
  메서드는 원래 파라미터 표기를 유지합니다). `@autoclosure @escaping` 인자는
  테스트가 기록된 클로저를 실행할 때까지 평가하지 않습니다. 일반 `@autoclosure`를
  포함한 nonescaping 클로저는 보관할 수 없으므로 지원하지 않는 형태라는 진단을
  냅니다. optional 클로저, variadic 클로저 배열, C 함수 포인터
  (`@convention(c)`)는 계속 보관할 수 있습니다. 매크로는 파라미터에 적힌 타입만
  보고 클로저를 알아봅니다. typealias 뒤에 있는 함수 타입
  (`typealias Visitor = (Int) -> Void`)은 다른 이름 있는 타입과 똑같이 보이므로,
  매크로는 `_ visit: Visitor`가 nonescaping 클로저라는 것을 알 수 없습니다. 이때
  mock은 생성되고, Swift가 expansion 안에서 escape 오류를 보고합니다.
  requirement에 함수 타입을 직접 쓰거나, 클로저를 보관하는 것이 계약에 포함될
  때는 `@escaping Visitor`로 쓰세요.
* **variadic 인자** — 메서드는 원래의 variadic 호출 문법을 유지하고 호출 기록에는
  배열을 저장합니다. 인자가 없으면 빈 배열을 저장합니다.
* **소유권 파라미터** — witness에는 `consuming`, `borrowing`, `sending`을
  보존하고 기록 필드에서는 제거합니다. borrowing과 consuming 인자는 호출 기록과
  generic handler 인자에 명시적으로 복사합니다. `Sendable` mock은 lock에
  들어가기 전에 `sending` 인자도 같은 방식으로 복사합니다. 기록할 값은
  `Copyable`과 `Escapable`이어야 합니다. 전달 전용 반환값과 noncopyable generic 입력에는
  직접 작성한 mock을 사용하세요.
* **protocol의 `Self`** — witness와 저장 타입에서 구체적인 final mock class를
  가리킵니다. 중첩 호출 기록의 인자도 같은 class를 가리키며, `Self` 반환값이나
  property에 다른 mock 인스턴스를 설정할 수 있습니다.
* **동시성** — 상속 절이나 `where Self: Sendable`로 `Sendable`을 상속하는
  protocol은 `InnoDITesting` product의 lock 기반 호출·stub storage를 받습니다.
  snapshot과 reset-safe 지원 타입은 unchecked conformance를 쓰지 않습니다. 컴파일러는 여전히 `Sendable`이 아닌
  인자, 결과, stored property를 거부합니다. 일반 protocol은 단일 executor
  mock으로 남습니다.
* **Actor 격리** — protocol 수준의 `@MainActor`를 생성된 mock class에 복사해,
  변경 가능한 테스트 상태를 모두 main actor에 둡니다.
  명시적인 `nonisolated` protocol은 기본 MainActor 격리를 사용하는 target에서도
  `nonisolated` mock을 생성합니다. 이런 target에서 격리를 따로 쓰지 않은
  protocol과 mock은 MainActor에 남습니다.
* **Availability** — mock은 protocol과 그것을 감싸는 선언의 `@available`을
  물려받습니다. requirement 자체의 `@available`이 deprecated나 renamed 표시,
  `noasync`만 담고 있으면 받아들입니다. 그 `@available`이 도입하는 platform
  버전은 InnoDI의 최소 platform(iOS 17, macOS 14, Mac Catalyst 17, tvOS 17,
  watchOS 10, visionOS 1), protocol, 또는 감싸는 선언이 이미 보장할 때 받아들입니다.
  어떤 consumer도 그보다 낮게 배포할 수 없기 때문입니다. 그보다 늦은 버전,
  `obsoleted:`, `unavailable`은 거부합니다. mock은 requirement의 stub을 stored
  property에 두는데 Swift는 stored property를 potentially unavailable로 만들 수
  없고, 매크로는 배포 대상을 볼 수 없습니다. 그런 availability는 protocol에
  붙이세요.
* **optional 반환** — optional 여부는 적힌 타입으로 정합니다. `T?`, `T!`,
  `Optional<T>`, `Swift.Optional<T>`는 optional입니다. 이들의 `nameReturnValue`
  slot에 대입한 `nil`은 설정된 stub이며 메서드가 그 값을 반환합니다. `T!`는
  `T?`로 저장하고 stub합니다. `() -> Int?`처럼 결과가 optional인 함수 타입은
  optional이 아닙니다. optional이 아닌 반환에 `nil`을 대입하면 stub은 missing
  상태로 남습니다. 매크로는 typealias를 해석할 수 없으므로 typealias로 쓴
  반환(`typealias MaybeInt = Int?`)은 optional이 아닌 것으로 봅니다. 그 `nil`
  결과를 stub하려면 `.some(nil)`을 대입하세요. property setter는 typealias 뒤에
  있는 것을 포함해 모든 optional 타입에서 `nil`을 받습니다.
* **상호작용 검증** — 함수가 있는 생성 mock은 모두 `recordedCallCounts`를
  노출합니다. 모든 property, 값을 반환하는 함수, throwing 함수, generic
  handler는 생성된 slot에 값을 대입할 때까지 `missingStubSelectors`에
  들어갑니다. 설정 여부 flag는 optional storage와 별개이므로, 정당한 `nil`
  property나 optional 반환을 대입해도 그 stub은 설정된 것으로 표시됩니다(위의
  optional 반환 참고). 동작 전에 `DIStubValidation.requireAllStubbed`를
  실행하고, 같은 selector와 `recordedCallCounts`를 `DIInteractionValidation`에
  넘겨 strict 또는 recording-only 검증을 하세요.
* **Reset** — 비어 있지 않은 생성 mock은 모두 `innoDIReset(_:)`,
  `innoDICallHistoryGeneration`, `innoDICallHistorySnapshot`을 노출합니다.
  설정한 stub을 유지하면서 호출 기록만 지우려면 `.calls`를, 호출을 지우고 모든
  stub을 missing 상태로 되돌리려면 `.all`을 쓰세요. 호출 기록마다 generation이
  들어갑니다.
  `generation`은 이 metadata를 위한 이름입니다. 같은 이름의 입력 인자는
  `generation2`에 기록하며, 그 필드가 이미 있으면 다음 사용 가능한 숫자 suffix를
  씁니다. 메서드의 외부 인자 label은 바뀌지 않습니다.

## Reset과 generation 의미

`innoDIReset(_:)`은 자신이 닫는 generation의 원자적 snapshot을 반환한 뒤
mock을 다음 generation으로 넘깁니다. 그래서 경쟁하는 호출도 결정적으로
처리됩니다. 그 호출은 반환된 이전 generation의 개수나 새 generation 중
한쪽에만 나타나고, 둘 다에 나타나지 않습니다. `innoDICallHistorySnapshot`은
현재 generation과 모든 selector 개수를 하나의 집계 연산으로 읽습니다.

`Sendable` mock에서는 호출 기록, 집계 snapshot, stub 접근, reset이
`DIConcurrentMockState` 임계 영역 하나를 공유합니다. `@MainActor` mock에서는
MainActor 직렬화가 같은 순서를 보장합니다. 일반 mock은 문서화된 단일 executor
계약을 유지하므로, 호출자는 여러 executor에서 동시에 접근하면 안 됩니다.

메서드는 호출 기록과 stub 값을 캡처하는 시점에 활성인 generation에 속합니다.
그 뒤에 하는 작업은 이미 시작된 호출의 일부로 남으며, reset은 임의의 사용자
작업을 취소하지 않습니다. `.calls`는 모든 stub과 설정 flag를 보존합니다.
`.all`은 backing 값과 설정 flag를 함께 초기화하므로, reset 뒤에
`missingStubSelectors`가 그 멤버를 다시 보고합니다. 메서드 helper와 private
storage는 protocol requirement와, 호출 기록은 requirement가 쓰는 타입과 이름이
겹치지 않도록 조정합니다. 고정된 집계
API(`recordedCallCounts`, `missingStubSelectors`, public reset/history 멤버)와
충돌하면 fail closed합니다. `handler`나 `generation`이라는 파라미터 이름은
계속 사용할 수 있으며, 생성된 지역 변수가 그 값을 가리지 않습니다. 조정된
helper를 참조할 때는 expansion을 확인하세요. 그 이름도 생성되는 형태의
일부입니다.

## 아직 지원하지 않는 것

매크로는 다음 requirement를 `mock.unsupported-member` 경고로 의도적으로
거부합니다. 이 중 하나라도 있으면 깨진 conformance가 생성되므로, InnoDI는 부분
mock을 합성하지 않습니다.

* `static`과 `class` requirement(RFC 0001 4단계).
* custom global-actor protocol과 개별 actor 격리 requirement. protocol 수준의
  `@MainActor`는 지원합니다. 매크로는 attribute의 선언이 아니라 이름만 볼 수
  있으므로, 이름이 `Actor`로 끝나는 attribute(`@DatabaseActor`,
  `@Feature.SessionActor`)를 custom global actor로 인식합니다. 다른 이름의 global
  actor는 인식하지 못합니다. 이때 mock은 그 attribute 없이 생성되고 Swift가
  conformance에서 mock의 격리를 추론하므로, 테스트 코드는 그 actor에서 mock에
  접근해야 합니다.
* `init` requirement, `typealias` 멤버, `#if` 블록 안의 멤버. 진단은 `#if`
  블록을 첫 requirement와 조건으로 표시합니다. 예: `debugOnly (inside #if DEBUG)`.
* `mutating`이 아닌 함수 requirement modifier. `nonisolated`, `borrowing`,
  `consuming`도 포함합니다.
* `subscript` requirement(아직 안정적인 lowering이 없습니다).
* `inout` 파라미터(호출 기록 storage에 복사 정책이 필요합니다).
* nonescaping `@autoclosure`를 포함한 nonescaping 클로저 파라미터. 클로저를
  보관하는 것이 실제 protocol 계약에 포함될 때만 `@escaping`으로 바꾸세요.
  그렇지 않으면 직접 작성한 mock을 사용하세요.
* `sending` 반환값. 보관한 stub은 호출할 때마다 다른 곳과 분리된 값을 전달한다고
  보장할 수 없습니다. 명시적인 noncopyable 또는 nonescapable generic
  파라미터도 생성된 호출 기록에 저장할 수 없습니다.
* `rethrows` requirement. typed `throws(ErrorType)`는 non-generic
  requirement에서 지원하며, generic typed-throws requirement는 부분
  conformance를 생성하지 않고 소스 attribute에서 실패합니다.
* `Sendable` protocol의 generic requirement와 parameter pack(`each T`).
* opaque `some` 반환 타입, 그리고 `[some Sequence<Int>]`처럼 non-generic
  requirement의 파라미터 타입 어디에든 있는 `some`.
* InnoDI의 최소 platform과 protocol의 availability를 넘는 requirement 자체의
  platform `@available`(위의 Availability 참고).
* associated type. 그런 mock은 직접 작성하세요. pinning과 모듈 간 해석 경로는
  RFC 0010에서 다룹니다.
* 상속 절에 쓰든 `where Self: Parent`로 쓰든 `AnyObject`와 `Sendable`이 아닌
  protocol 상속, 그리고 그 밖의 protocol `where` requirement. attached peer
  매크로는 파일이나 모듈을 넘어 상속된 requirement를 볼 수 없으므로, InnoDI는
  conformance가 불완전할 수 있는 mock을 생성하지 않고 fail closed합니다.

생성 코드가 쓰는 나머지 표준 타입 `String`, `Int`, `UInt64`, `Void`,
`Sendable`, `Equatable`, `CustomStringConvertible`은 모듈 접두사 없이
표기합니다. `Swift`라는 타입이 있으면 `Swift.`가 깨지기 때문입니다. protocol을
선언한 위치에서 보이는 같은 이름의 타입(예: 중첩된 `struct String`)은 그 표기를
가로채고, mock은 확장 코드 안에서 컴파일에 실패합니다. 그 타입의 이름을
바꾸거나 protocol을 그 범위 밖에 선언하세요. `Error`와 `Result`는 위에서 설명한
예약 별칭을 거치므로 영향을 받지 않습니다.

protocol에 멤버가 하나도 없으면 매크로는 정보성 `mock.experimental-skeleton`
note를 내어, 도입하는 쪽이 매크로 plugin이 attribute를 봤는지 확인할 수 있게
합니다.

## 진단

| 코드 | 심각도 | 원인 |
|---|---|---|
| `mock.requires-protocol` | error | `@GenerateMock`이 protocol 선언이 아닌 곳에 붙었습니다. |
| `mock.experimental-skeleton` | note | protocol에 멤버가 없어 매크로가 빈 mock skeleton을 생성합니다. |
| `mock.unsupported-member` | warning | protocol 멤버 하나 이상이 합성을 막습니다. 해당 이름이 진단 메시지에 나옵니다. |

DiagnosticsGuide 문서는 모든 InnoDI 진단을 같은 코드로 나열하고 복구 방법으로
연결합니다.

## InnoDI mock으로 부족할 때

`@GenerateMock`은 InnoDI가 호출 위치를 모호하게 남기지 않고 합성할 수 있는
protocol 형태만 의도적으로 다룹니다. 테스트가 위에서 말한 지원하지 않는
requirement(associated type, `subscript`, `inout`, `rethrows`, opaque 반환,
`static`/`class` 멤버)를 만나면, 생성된 형태를 그 자리에서 확장하기보다 외부
mocking framework를 쓰기를 권장합니다.

InnoDI와 함께 쓰기 좋은 출발점:

* protocol에 `static` requirement, custom global actor, associated-type
  binding이 필요하면 protocol-witness나 partial-mock 패턴을 지원하는 서드파티
  라이브러리가 잘 맞습니다.
* 작은 protocol에는 손으로 쓴 conforming struct/class가 여전히 가장 가벼운
  선택입니다. 매크로는 반복되는 boilerplate를 없애려는 것이지, 일회성
  conformance를 대체하려는 것이 아닙니다.
* 아직 설계 중이라 빠르게 바뀌는 protocol에는 API가 안정될 때까지 손으로 쓴
  mock을 쓰세요. 형태가 정해지면 `@GenerateMock`으로 바꾸는 일은 기계적입니다.

InnoDI overrides builder는 conforming 인스턴스라면 무엇이든 받으므로, mock
라이브러리 선택은 컨테이너 표면과 무관합니다. 외부 mock은 test target에만 두고
버전을 `InnoDI`와 따로 고정하세요. 생성된 경로와 손으로 쓴 경로는 그래프
검증에 영향을 주지 않고 함께 쓸 수 있습니다.

## 안정성

* `@GenerateMock`은 InnoDI 7.1.0부터 정식(GA) API입니다. attribute와
  *생성되는* 멤버 형태(storage 이름, helper struct 이름, 호출 기록 멤버)에
  semantic versioning이 적용됩니다. 그 형태를 바꾸려면 major 버전이 필요합니다.
* 진단 코드 `mock.experimental-skeleton`은 이름을 유지합니다. 진단 코드는
  안정적인 식별자이기 때문입니다.
* "아직 지원하지 않는 것"에 있는 requirement는 계속 거부됩니다. 나중에 그중
  하나를 지원하는 것은 호환되는 추가입니다.
* RFC 0001의 `bundleWithOverrides:` 파라미터는 이후 단계를 위해 예약돼
  있습니다. `Sendable` 동작은 protocol 상속에서 추론하므로, 격리가 production
  계약과 어긋날 수 없습니다.

## See Also

- [RFC 0001 — Macro-driven mock generation](https://github.com/InnoSquadCorp/InnoDI/blob/main/docs/rfcs/0001-macro-mock-generation.md)
- <doc:DiagnosticsGuide>
- <doc:Validation>
