import SwiftUI
import InvestEasyCore

struct NewsView: View {
    @Environment(AppSession.self) private var session
    @State private var model = NewsViewModel()

    var body: some View {
        List {
            if let errorMessage = model.errorMessage {
                Section {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                }
            }

            ForEach(model.items, id: \.stableID) { item in
                newsRow(item)
                    .onAppear {
                        if item.stableID == model.items.last?.stableID {
                            Task { await loadNextPage() }
                        }
                    }
            }

            if model.isLoading {
                HStack {
                    Spacer()
                    ProgressView()
                    Spacer()
                }
            }

            if !model.hasMore && !model.items.isEmpty {
                Text("没有更多新闻")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("新闻")
        .refreshable {
            await model.refresh(api: session.api)
            if model.requiresLogin {
                session.handleUnauthorized()
            }
        }
        .task {
            await loadNextPage()
        }
    }

    @ViewBuilder
    private func newsRow(_ item: NewsItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let imageUrl = item.imageUrl, let url = URL(string: imageUrl) {
                AsyncImage(url: url) { image in
                    image
                        .resizable()
                        .scaledToFill()
                } placeholder: {
                    Rectangle()
                        .fill(Color.secondary.opacity(0.15))
                }
                .frame(height: 160)
                .clipped()
                .cornerRadius(8)
            }
            Text(item.title)
                .font(.headline)
            if let description = item.description, !description.isEmpty {
                Text(description)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
            HStack {
                if let source = item.source {
                    Text(source)
                }
                if let publishedAt = item.publishedAt {
                    Text(String(publishedAt.prefix(16)).replacingOccurrences(of: "T", with: " "))
                }
                Spacer()
                if let urlString = item.url, let url = URL(string: urlString) {
                    Link("原文", destination: url)
                        .font(.caption)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    private func loadNextPage() async {
        await model.loadNextPage(api: session.api)
        if model.requiresLogin {
            session.handleUnauthorized()
        }
    }
}
