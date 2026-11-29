import SwiftUI
import PhotoCraftCore
import PhotoCraftImaging

struct RawPeopleMaskPanel: View {
  let choices: [RawPeopleChoice]
  let options: RawPeopleOptions?
  let selected: Int?
  let busy: Bool
  let refining: Bool
  let error: String?
  @Binding var features: Set<RawPeopleFeature>
  @Binding var separateMasks: Bool
  let choose: (RawPeopleChoice) -> Void
  let preview: (Set<RawPeopleFeature>) -> Void
  let cancel: () -> Void
  let create: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 9) {
      Text("People").font(.subheadline.weight(.semibold))
      if !choices.isEmpty {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 62), spacing: 6)], alignment: .leading, spacing: 8) {
          ForEach(choices) { choice in
            Button { choose(choice) } label: {
              VStack(spacing: 4) {
                Group {
                  if let picture = choice.thumbnail {
                    Image(decorative: picture, scale: 1).resizable().scaledToFill()
                  } else {
                    Image(systemName: choice.id == 0 ? "person.2.fill" : "person.fill")
                      .font(.system(size: 17)).frame(maxWidth: .infinity, maxHeight: .infinity)
                  }
                }
                .frame(width: 36, height: 36)
                .background(.quaternary)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                Text(choice.title).font(.caption).lineLimit(1).minimumScaleFactor(0.75)
              }
              .frame(maxWidth: .infinity)
              .padding(.vertical, 3)
            }
            .buttonStyle(.bordered)
            .tint(choice.id == selected ? .accentColor : nil)
            .accessibilityAddTraits(choice.id == selected ? .isSelected : [])
            .disabled(busy)
          }
        }
      }
      if let options {
        ForEach(options.features) { feature in
          Toggle(feature.title, isOn: Binding(get: { features.contains(feature) }, set: { enabled in
            if enabled {
              if feature == .entirePerson { features = [.entirePerson] }
              else { features.remove(.entirePerson); features.insert(feature) }
            } else { features.remove(feature) }
            preview(features)
          }))
          .onHover { inside in if !busy { preview(inside ? [feature] : features) } }
          .disabled(busy)
        }
        if !refining, features.count > 1 {
          Toggle("Create \(features.count) separate masks", isOn: $separateMasks).disabled(busy)
        }
      }
      if busy {
        HStack(spacing: 8) {
          ProgressView().controlSize(.small)
          Text(choices.isEmpty ? "Finding people…" : "Preparing People mask…").font(.caption)
        }
      }
      if let error { Text(error).font(.caption).foregroundStyle(.red) }
      HStack {
        Button("Cancel", action: cancel)
        Spacer()
        Button("Create", action: create)
          .disabled(busy || options == nil || features.isEmpty)
      }
    }
  }
}
