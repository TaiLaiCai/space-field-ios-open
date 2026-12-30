import Foundation

struct Question: Identifiable {
    let spot: Spot
    let issue: Issue

    var id: ActionKey { ActionKey(spotID: spot.id, issue: issue) }
    var answer: Bool? { spot[issue] }
    var answerText: String {
        guard let answer else { return "未查" }
        return answer ? "是" : "否"
    }
}

/// Current projection of one home. No inferred answers, defaults or cached conclusions.
struct Report {
    let home: Home
    let spots: [Spot]
    let questions: [Question]
    let actions: [Question]
    let completed: Set<ActionKey>

    init(home: Home, snapshot: Snapshot) {
        self.home = home
        let local = snapshot.spots.filter { $0.homeID == home.id }
        spots = local
        let items = local.flatMap { spot in
            Issue.allCases.map { Question(spot: spot, issue: $0) }
        }
        questions = items
        let observed = items.filter { $0.answer == true }
        actions = observed
        completed = snapshot.done.intersection(observed.map(\.id))
    }

    var answered: Int { questions.filter { $0.answer != nil }.count }
    var pending: Int { actions.count - completed.count }
    var firstUnanswered: Int? { questions.firstIndex { $0.answer == nil } }
    var unplaced: Int { spots.filter { $0.sector == nil }.count }
    var progressText: String {
        spots.isEmpty ? "尚无点位" : "已查 \(answered) / \(questions.count) 项"
    }
}

extension Snapshot {
    func report(for id: UUID) -> Report? {
        guard let home = homes.first(where: { $0.id == id }) else { return nil }
        return Report(home: home, snapshot: self)
    }
}
