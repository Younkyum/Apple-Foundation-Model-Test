//
//  ContentView.swift
//  Apple Foundation Text
//
//  Created by YounkyumJin on 11/8/25.
//

import SwiftUI
import Combine
import Foundation
import FoundationModels

// Simple message model
struct ChatMessage: Identifiable, Equatable {
    enum Role { case user, assistant }
    let id = UUID()
    let role: Role
    let text: String
}

@MainActor
final class ChatViewModel: ObservableObject {
    @Published var messages: [ChatMessage] = [
        ChatMessage(role: .assistant, text: "안녕하세요! 애플 파운데이션 모델로 무엇이든 물어보세요.")
    ]
    @Published var isSending = false

    private var session: LanguageModelSession? = {
        // 기본 지시문: 한국어, 간결하고 안전하게 답변
        let instructions = """
        당신은 친절한 한국어 어시스턴트입니다. 사용자의 질문에 간결하고 정확하게 답변하세요.
        위험하거나 부적절한 내용은 거절하고, 가능한 경우 대안을 제안하세요.
        """
        // 세션 생성 (필요 시 도구/옵션 확장 가능)
        return LanguageModelSession(instructions: instructions)
    }()

    // Append a user message and request an assistant reply using Foundation Models
    func send(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        messages.append(ChatMessage(role: .user, text: trimmed))
        isSending = true
        do {
            let reply = try await generateReply(context: messages)
            messages.append(ChatMessage(role: .assistant, text: reply))
        } catch {
            messages.append(ChatMessage(role: .assistant, text: "오류가 발생했어요: \(error.localizedDescription)"))
        }
        isSending = false
    }

    // MARK: - Foundation Models text generation
    // This uses Apple's on-device Foundation Models framework to produce a completion based on the chat history.
    private func generateReply(context: [ChatMessage]) async throws -> String {
        // 모델 가용성 확인
        let systemModel = SystemLanguageModel.default
        switch systemModel.availability {
        case .available:
            break
        case .unavailable(.deviceNotEligible):
            return "이 기기는 Apple Intelligence를 지원하지 않아 모델을 사용할 수 없습니다."
        case .unavailable(.appleIntelligenceNotEnabled):
            return "설정에서 Apple Intelligence를 활성화한 뒤 다시 시도하세요."
        case .unavailable(.modelNotReady):
            return "모델이 준비 중입니다. 잠시 후 다시 시도하세요."
        case .unavailable(let reason):
            return "모델을 사용할 수 없습니다: \(reason)"
        }

        // 대화 이력을 간단한 템플릿으로 프롬프트 구성
        var prompt = "다음은 사용자와 어시스턴트의 대화입니다. 친절하고 간결하게 한국어로 답변하세요.\n\n"
        for msg in context {
            switch msg.role {
            case .user:
                prompt += "사용자: \(msg.text)\n"
            case .assistant:
                prompt += "어시스턴트: \(msg.text)\n"
            }
        }
        prompt += "어시스턴트: "

        // 세션 준비 (컨텍스트 유지를 위해 재사용)
        let activeSession: LanguageModelSession
        if let s = session {
            activeSession = s
        } else {
            activeSession = LanguageModelSession()
            session = activeSession
        }

        // 옵션 조정 (필요 시 튜닝)
        let options = GenerationOptions(temperature: 0.7)

        // 모델 호출
        let response = try await activeSession.respond(to: prompt, options: options)
        return response.content
    }
}

struct ContentView: View {
    @StateObject private var viewModel = ChatViewModel()
    @State private var input: String = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            ForEach(viewModel.messages) { message in
                                messageBubble(message)
                                    .id(message.id)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }
                    .background(Color(.systemBackground))
                    .onChange(of: viewModel.messages) { _, _ in
                        if let lastID = viewModel.messages.last?.id {
                            withAnimation { proxy.scrollTo(lastID, anchor: .bottom) }
                        }
                    }
                }

                Divider()

                HStack(spacing: 8) {
                    TextField("메시지를 입력하세요", text: $input, axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                        .lineLimit(1...6)

                    Button {
                        let text = input
                        input = ""
                        Task { await viewModel.send(text) }
                    } label: {
                        if viewModel.isSending {
                            ProgressView()
                        } else {
                            Image(systemName: "paperplane.fill")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(viewModel.isSending || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.all, 12)
                .background(.ultraThinMaterial)
            }
            .navigationTitle("파운데이션 챗")
        }
    }

    @ViewBuilder
    private func messageBubble(_ message: ChatMessage) -> some View {
        let isUser = message.role == .user
        HStack {
            if isUser { Spacer(minLength: 24) }
            Text(message.text)
                .padding(12)
                .foregroundStyle(isUser ? .white : .primary)
                .background(isUser ? Color.accentColor : Color.secondary.opacity(0.15))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .frame(maxWidth: UIScreen.main.bounds.width * 0.72, alignment: isUser ? .trailing : .leading)
            if !isUser { Spacer(minLength: 24) }
        }
    }
}

#Preview {
    ContentView()
}
