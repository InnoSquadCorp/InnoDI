# 소유권이 있는 비동기 준비

비동기 생성에 명시적 owner, 상태 관찰, 취소, 재시도가 필요하면
``DIAsyncScope``를 사용합니다. 하나의 scope는 동시에 들어온 waiter를 하나의
작업으로 합칩니다. waiter 취소는 그 대기만 취소하고,
``DIAsyncScope/close()``는 소유 작업을 취소하며 모든 waiter를 재개한 뒤 새
작업 시작을 영구적으로 막습니다.

```swift
let profile = DIAsyncScope(providerID: "App.profile") {
    try await loadProfile()
}

let status = await profile.prepare()
try Task.checkCancellation()
guard status.state == .ready else { return }
```

``DIAsyncPreparationPlan``은 명시적 provider 의존 그래프를 검증하고 선택한
provider와 전이 의존성만 준비합니다. 의존성이 실패하면 downstream node는
시작하지 않고 차단한 provider ID와 함께 `blocked`로 보고합니다. 선택하지 않은
provider는 실행하지 않습니다.

```swift
let plan = try DIAsyncPreparationPlan(nodes: [
    DIAsyncPreparationNode(provider: session),
    DIAsyncPreparationNode(
        provider: profile,
        dependencies: ["App.session"]
    ),
])
let report = try await plan.prepare(["App.profile"])
```

선택 준비 결과에 `failed` 또는 `cancelled`가 있으면
``DIAsyncPreparationPlan/retry(_:)``로 재시도합니다. 실패 provider와 선택된
downstream만 함께 새 generation으로 전환하고 준비된 부모 의존성은 유지합니다.
영향 범위에 실행 중이거나 닫힌 provider가 있으면 아무 generation도 바꾸기 전에
재시도를 거부합니다. 방금 취소한 provider를 아직 기다리는 downstream provider도
여기에 해당합니다. ``DIAsyncScope/cancel()``은 반환 전에 자기 scope만
`cancelled`로 바꾸고, downstream scope는 자신의 작업이 반환될 때 `cancelled`가
됩니다. 재시도 전에 실행 중인 downstream scope도 함께 취소하거나, 각 scope의
`value()` 읽기가 그 scope가 정리된 뒤 `CancellationError`를 던질 때까지
기다리세요. 개별 ``DIAsyncScope/retry()``는 해당 scope가 실패했거나 소유 작업이
취소된 뒤에만 호출합니다.

재시도는 선택된 `DIAsyncScope`를 provider ID 순서대로 예약한 뒤 상태를
검증합니다. 영향받는 generation을 모두 변경한 후 예약을 해제하며,
`value`·`status`·개별 retry/reset·완료·close는 이 경계를 기다립니다.
commit 전 취소는 아무것도 변경하지 않고 예약을 해제합니다. commit 중 취소가
일부 generation만 변경된 상태를 남기지는 않습니다. commit 이후의 prepare는
일반적인 취소·실패·종료 결과를 보고할 수 있습니다.

사용자 정의 `DIAsyncPreparing`은 prepare/close에 계속 사용할 수 있지만,
취소에 협조해야 합니다. Plan은 기다리던 사용자 메서드가 반환된 뒤에 취소를
확인할 수 있습니다.
plan retry는 `nonTransactionalProvider`로 변경 전에 거부합니다. 사용자 reset의
부분 실패를 안전하게 되돌릴 수 없기 때문입니다. 트랜잭션 재시도에는 소유 작업을
`DIAsyncScope`로 감싸 사용하세요.

`DIAsyncScope.resetForSubgraphRetry()`는 concrete·existential·generic 호출
모두 명시적인 `async throws`이며 idle/ready/failed/cancelled에서 초기화하고
running/closed는 거부합니다. 실패 전용 `retry()`와는 별개입니다. 예약 대기가
있으므로 actor 내부에서도 status/retry/reset/close는 비동기 호출입니다.

이미 취소된 task는 factory를 시작하지 않습니다. waiter 또는 prepare 요청
하나를 취소해도 owner의 공통 작업은 유지합니다. Nonthrowing scope `prepare()`는
실제 provider 상태를 반환하므로 idle, running, ready일 수 있습니다. Throwing
plan `prepare(_:)`는 provider가 동시에 ready가 되었어도 호출자가 취소됐다면
`CancellationError`를 던집니다. 나중에 읽거나 준비해서 기존 작업을 다시 기다리세요.
호출자 취소만으로 retry가 가능해지지는 않습니다. 소유 작업이 `CancellationError`를 던지면 scope도 `cancelled`가
되고 재시도할 수 있습니다. 재시도는 새로운 generation에서 시작하며 이전 child
결과와 섞이지 않습니다.

InnoDI가 소유하는 범위는 전달된 operation으로 만든 작업뿐입니다. 서비스
내부에서 별도로 만든 작업은 해당 서비스가 관리해야 하며 취소는 협조적으로
동작합니다.

상태 보고서는 provider ID, generation, 상태, 오류의 reflected type만 기록합니다.
직접 waiter에는 원본 오류를 돌려주지만 보고서는 오류 값, 입력 값, token, 기타
애플리케이션 payload를 직렬화하지 않습니다. 취소 결과에는 오류 payload가
없습니다.

## 컨테이너 provider와 scope 중 선택하기

`@Provide(.shared, initialization: .onDemand, asyncFactory:)`로 선언한 컨테이너
member는 이미 scope 기반 provider를 소유합니다. 첫 읽기에서 시작하고, 동시에
들어온 읽기를 합치며, 생성된 `closeAsyncProviders()`로 닫힙니다. 컨테이너
member에 소유자가 닫을 수 있는 지연 생성만 필요하다면 이 방식을 선택하세요.
Provider 수명은 <doc:Provide>를 참고하세요.

지원되는 컨테이너 그래프에 선택적 준비, 상태 관찰, 취소, 재시도까지 필요하다면
`@DIContainer(generateOwned: true)`로 opt-in하고 `makeOwned`를 사용하세요.
생성된 owner는 `prepare`, `requireReady`, `status`, `cancel`, `retry`, `close`를
제공합니다. 한 번의 작업에는 준비 상태를 확인하고 정리를 기다리는
`withPrepared`를 사용할 수 있습니다. Owner 생성은 eager provider가 ready가 될
때까지 기다리지 않습니다. 지원하는 선언과 borrowing 경계는
<doc:OwnedContainers>를 참고하세요.

애플리케이션이 scope를 직접 관리하거나 ``DIAsyncPreparationPlan``을 수동으로
구성해야 한다면 ``DIAsyncScope``를 `@Input`으로 주입하세요. 주입된 scope는
borrowed 값이므로 생성된 owner를 닫아도 해당 input은 닫히지 않습니다. Scope를
생성한 애플리케이션에서 정리를 책임져야 합니다.
