import AppKit
import RelaybarCore

struct SignInEnd {
    let stopped: Bool
    let unsigned: [String]
}

@MainActor
final class SignInSession {
    private let pool: PoolController
    private let panel: PoolProgressPanel
    private let management: PoolManagement
    private var ids: [String]
    private let single: Bool
    private let target: String?
    private let reSignIn: Bool
    private let stoppable: Bool
    private var done: Set<String> = []
    private var waiting: Int?
    private var link: URL?
    private var cancelling = false
    private var task: Task<Void, Never>?
    private var ended: CheckedContinuation<SignInEnd, Never>?
    private(set) var active = true

    init(
        pool: PoolController, panel: PoolProgressPanel, management: PoolManagement, only: String? = nil, target: String? = nil,
        reSignIn: Bool = false, canStop: Bool = true
    ) {
        self.pool = pool
        self.panel = panel
        self.management = management
        single = only != nil
        self.target = target
        self.reSignIn = reSignIn
        stoppable = canStop
        ids = only.map { [$0] } ?? pool.app.accounts.map(\.id)
    }

    func run() async -> SignInEnd {
        panel.showSignIn(ids.compactMap(entry), canStop: !single && stoppable, reSignIn: reSignIn)
        panel.onAction = { [weak self] index, action in self?.handle(index, action) }
        panel.onAdd = { [weak self] in self?.pool.app.chooseAndAddAccount() }
        if reSignIn, single, !ids.isEmpty { start(0, copy: false) }
        return await withCheckedContinuation { continuation in
            ended = continuation
            panel.onDone = { [weak self] in self?.end(stopped: false) }
            panel.onStop = { [weak self] in self?.end(stopped: true) }
        }
    }

    func accountsChanged() -> Bool {
        guard !single else { return false }
        let known = Set(ids)
        for account in pool.app.accounts where !known.contains(account.id) {
            ids.append(account.id)
            if let item = entry(account.id) { panel.append(item) }
        }
        return true
    }

    private func account(_ id: String) -> Account? {
        pool.app.accounts.first { $0.id == id }
    }

    private func entry(_ id: String) -> SignInEntry? {
        guard let account = account(id) else { return nil }
        return SignInEntry(
            name: account.menuName, email: account.label, logo: pool.app.logo(for: account),
            color: account.tint == .plain ? .labelColor : account.tint.color)
    }

    private func end(stopped: Bool) {
        guard let continuation = ended else { return }
        ended = nil
        active = false
        task?.cancel()
        pool.signing = false
        let unsigned = ids.filter { !done.contains($0) }.compactMap { account($0)?.menuName }
        continuation.resume(returning: SignInEnd(stopped: stopped, unsigned: unsigned))
    }

    private func handle(_ index: Int, _ action: SignInAction) {
        guard active, ids.indices.contains(index) else { return }
        switch action {
        case .signIn, .copyLink:
            let copy = action == .copyLink
            if copy, waiting == index {
                Task { await reopen(index, copy: true) }
                return
            }
            guard waiting == nil else { return }
            guard !pool.signing else {
                return pool.app.show("A sign-in is already open", "Finish it in the browser, then try again.")
            }
            start(index, copy: copy)
        case .openAgain:
            Task { await reopen(index, copy: false) }
        case .cancel:
            guard !cancelling else { return }
            cancelling = true
            let old = task
            old?.cancel()
            Task {
                await old?.value
                cancelling = false
                guard active, waiting == index else { return }
                task = nil
                waiting = nil
                pool.signing = false
                panel.set(index, .ready)
            }
        }
    }

    private func signInTool(_ index: Int = 0, copy: Bool = false) -> PoolSignIn {
        PoolSignIn(
            management: management,
            open: { [weak self] url in
                Task { @MainActor in
                    self?.link = url
                    self?.deliver(url, to: index, copy: copy)
                }
            })
    }

    private func deliver(_ url: URL, to index: Int, copy: Bool) {
        guard copy else {
            _ = NSWorkspace.shared.open(url)
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
        panel.copied(index)
    }

    private func reopen(_ index: Int, copy: Bool) async {
        guard waiting == index, !cancelling else { return }
        if let link, await signInTool().isLive(link) {
            return deliver(link, to: index, copy: copy)
        }
        guard waiting == index, !cancelling else { return }
        let old = task
        old?.cancel()
        await old?.value
        guard active, waiting == index else { return }
        start(index, copy: copy)
    }

    private func start(_ index: Int, copy: Bool) {
        guard let account = account(ids[index]) else { return }
        waiting = index
        link = nil
        pool.signing = true
        panel.set(index, .waiting)
        let tool = signInTool(index, copy: copy)
        let kind = pool.kind(of: account)
        let inputs = pool.inputs()
        let row = inputs.first { $0.id == account.id }
        if row?.email == nil {
            waiting = nil
            pool.signing = false
            panel.set(
                index,
                .problem("Relaybar could not read an email address for \(row?.name ?? account.menuName). Sign in locally again first."))
            return
        }
        let target = single ? self.target : nil
        let single = self.single
        let expected = row?.email
        task = Task { [weak self] in
            let outcome = await tool.signIn(kind: kind, target: target, expectedEmail: expected)
            guard !Task.isCancelled, let self, let row else { return }
            let allInputs = self.pool.inputs()
            let done = single ? self.done.union(Set(allInputs.map(\.id)).subtracting([row.id])) : self.done
            let result = await tool.settle(outcome, for: row, in: allInputs, done: done)
            guard !Task.isCancelled else { return }
            self.finish(index, row: row, result: result)
        }
    }

    private func finish(_ index: Int, row: PoolAccountInput, result: SignInResult) {
        waiting = nil
        pool.signing = false
        switch result {
        case .credited(let id):
            done.insert(id)
            if let at = ids.firstIndex(of: id) { panel.set(at, .done) }
            if id != row.id { panel.set(index, .ready) }
        case .wrong(let email):
            panel.set(index, .problem("That was \(email). Sign in as \(row.email ?? row.name)."))
        case .unfinished(let outcome):
            panel.set(index, .problem(outcome == .timedOut ? "That took too long." : outcome.message))
        }
    }
}
