import BuzzMasterCore
import SwiftUI

/// Panel C while live: who answers, the teams with their points, Reset.
struct LivePanel: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let note = model.beamerNote {
                Text(note).hintStyle()
            }
            if let answer = model.round.answer {
                FirstCard(model: model, answer: answer)
            } else {
                Text(status)
                    .font(.system(size: 14, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.stage))
            }

            Text("Teams").font(.system(size: 13, weight: .semibold)).padding(.top, 4)
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(model.teams) { team in
                        TeamRow(model: model, team: team, first: model.round.answer?.team == team.number)
                    }
                }
            }

            Text("Until the buzzers are connected, keys 1 to 9 and 0 are buzzers 1 to 10.").hintStyle()
            Button("Reset") { model.resetRound() }
                .buttonStyle(OutlineButtonStyle())
                .help("Open the buzzers again for all teams. Points stay.")
        }
        .padding(14)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var status: String {
        let round = model.round
        if let winner = round.winner {
            return "\(model.team(winner)?.name ?? "A team") was right. Reset opens the buzzers for the next question."
        }
        if round.isClosed { return "Every team was wrong. Reset opens the buzzers again." }
        if model.currentBlock == nil { return "Buzzers are off on this slide." }
        return "Buzzers are open. Waiting for the first press."
    }
}

/// The team that buzzed first, with its countdown, Right and Wrong.
struct FirstCard: View {
    @ObservedObject var model: AppModel
    let answer: Round.Answer

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(model.team(answer.team)?.name ?? "Team \(answer.team)")
                    .font(.system(size: 18, weight: .bold))
                    .lineLimit(1)
                Spacer()
                TimelineView(.periodic(from: .now, by: 0.1)) { _ in
                    Text("\(Int(answer.remaining(at: model.clock()).rounded(.up))) s")
                        .font(.system(size: 18, weight: .bold))
                        .monospacedDigit()
                }
            }
            Text("buzzed first · \(answer.block.points) points").font(.system(size: 13))
            HStack(spacing: 8) {
                Button("Right") { model.judgeRight() }
                Button("Wrong") { model.judgeWrong() }
            }
            .buttonStyle(CardButtonStyle())
        }
        .foregroundColor(.onBuzzRed)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.buzzRed))
    }
}

struct CardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .bold))
            .foregroundColor(.onBuzzRed)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(configuration.isPressed ? 0.7 : 1)))
            .contentShape(Rectangle())
    }
}

/// A team and its points. Click the points to type a new number.
struct TeamRow: View {
    @ObservedObject var model: AppModel
    let team: Team
    let first: Bool

    @State private var draft = ""
    @FocusState private var typing: Bool

    var body: some View {
        HStack(spacing: 8) {
            Text("\(team.number % 10)")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.quiet)
                .frame(width: 20, height: 20)
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.lineStrong))
                .help("Key \(team.number % 10)")
            Text(team.name).fontWeight(first ? .bold : .regular).lineLimit(1)
            Spacer()
            TextField("Points", text: $draft)
                .textFieldStyle(.plain)
                .font(.system(size: 14, weight: .bold).monospacedDigit())
                .multilineTextAlignment(.trailing)
                .focused($typing)
                .onSubmit { typing = false }
                .frame(width: 56)
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(typing ? Color.buzzRed : .clear))
                .help("Click to correct the points")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 7).fill(first ? Color.buzzRedSoft : .clear))
        .onAppear { draft = String(team.points) }
        .onChange(of: draft) { text in
            // Used while typing, so a click elsewhere loses nothing.
            if typing, let number = Int(text.trimmingCharacters(in: .whitespaces)), number != team.points {
                model.setPoints(team.number, number)
            }
        }
        .onChange(of: typing) { now in
            if !now { draft = String(team.points) }
        }
        .onChange(of: team.points) { new in
            if !typing { draft = String(new) }
        }
    }
}
