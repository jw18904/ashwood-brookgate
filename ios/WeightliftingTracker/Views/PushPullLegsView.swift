import SwiftUI

struct PushPullLegsView: View {
    var body: some View {
        VStack(spacing: 16) {
            ForEach(WorkoutType.allCases) { type in
                NavigationLink(value: HomeRoute.workout(type)) {
                    BigButtonLabel(title: type.title)
                }
            }
            Spacer()
        }
        .buttonStyle(.borderedProminent)
        .tint(.red)
        .padding(.horizontal)
        .padding(.top, 24)
        .navigationTitle("Push / Pull / Legs")
    }
}

#Preview {
    NavigationStack {
        PushPullLegsView()
    }
}
