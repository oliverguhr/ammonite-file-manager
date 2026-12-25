/// The single source of truth for what is selected in a file view.
///
/// Every view forwards its mouse and keyboard input to this model and renders the result, so that
/// selection behaves identically everywhere. All ranges refer to `order`, the visible entries in
/// reading order.
public struct SelectionModel: Equatable, Sendable {
    public typealias ID = FileEntry.ID

    public enum Direction: Sendable {
        case previous, next
        /// One row up or down; in a list this is the same as `previous` and `next`.
        case up, down
    }

    public enum Input: Equatable, Sendable {
        /// `toggling` is the Command key, `extending` the Shift key.
        case click(ID, toggling: Bool = false, extending: Bool = false)
        case arrow(Direction, extending: Bool = false)
        case selectAll
        /// A click on empty space or the Escape key.
        case clear
        /// The entries touched by a selection rectangle; `adding` is the Command key.
        case rectangle([ID], adding: Bool = false)
    }

    public private(set) var selected: Set<ID> = []
    /// The fixed end of ranges.
    public private(set) var anchor: ID?
    /// The moving end of ranges, from which the arrow keys continue.
    public private(set) var lead: ID?
    public private(set) var order: [ID] = []
    /// The number of entries per row.
    public var columns = 1

    private var positions: [ID: Int] = [:]

    public init(order: [ID] = [], columns: Int = 1) {
        self.columns = columns
        setOrder(order)
    }

    /// The selected entries in visible order.
    public var selectedInOrder: [ID] {
        selected.sorted { positions[$0]! < positions[$1]! }
    }

    public func position(of id: ID) -> Int? { positions[id] }

    /// Adopts a new visible order and drops everything that is no longer visible.
    public mutating func setOrder(_ newOrder: [ID]) {
        guard newOrder != order else { return }
        order = newOrder
        positions = Dictionary(uniqueKeysWithValues: newOrder.enumerated().map { ($1, $0) })
        selected = selected.filter { positions[$0] != nil }
        anchor = anchor.flatMap { positions[$0] == nil ? nil : $0 }
        lead = lead.flatMap { positions[$0] == nil ? nil : $0 }
    }

    /// Selects entries on behalf of the app, for example a folder that was just created.
    public mutating func select(_ ids: some Sequence<ID>) {
        selected = Set(ids).filter { positions[$0] != nil }
        let ordered = selectedInOrder
        anchor = ordered.first
        lead = ordered.last
    }

    public mutating func handle(_ input: Input) {
        switch input {
        case .click(let id, let toggling, let extending):
            guard positions[id] != nil else { return }
            if extending, let anchor {
                let range = range(from: anchor, to: id)
                selected = toggling ? selected.union(range) : range
                lead = id
            } else if toggling {
                selected.formSymmetricDifference([id])
                anchor = id
                lead = id
            } else {
                selectOnly(id)
            }

        case .arrow(let direction, let extending):
            guard let target = target(of: direction) else { return }
            if extending, let anchor {
                selected = range(from: anchor, to: target)
                lead = target
            } else {
                selectOnly(target)
            }

        case .selectAll:
            selected = Set(order)
            anchor = anchor ?? order.first
            lead = lead ?? order.last

        case .clear:
            selected = []
            anchor = nil
            lead = nil

        case .rectangle(let ids, let adding):
            let previous = adding ? selected : []
            select(ids)
            selected.formUnion(previous)
        }
    }

    private mutating func selectOnly(_ id: ID) {
        selected = [id]
        anchor = id
        lead = id
    }

    private func range(from start: ID, to end: ID) -> Set<ID> {
        let (first, last) = (positions[start]!, positions[end]!)
        return Set(order[min(first, last)...max(first, last)])
    }

    /// The entry that an arrow key leads to. Without a starting point it is the first or last entry.
    private func target(of direction: Direction) -> ID? {
        let forward = direction == .next || direction == .down
        guard let lead, let position = positions[lead] else { return forward ? order.first : order.last }
        let lastIndex = order.count - 1
        switch direction {
        case .previous: return order[max(position - 1, 0)]
        case .next: return order[min(position + 1, lastIndex)]
        case .up: return order[position >= columns ? position - columns : position]
        case .down:
            // From above a short last row the selection moves to its last entry.
            let hasRowBelow = position / columns < lastIndex / columns
            return order[hasRowBelow ? min(position + columns, lastIndex) : position]
        }
    }
}
