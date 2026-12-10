import SwiftUI
import UIKit

struct LockScreenView: View {
    let gate: FaceIDGate

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(uiColor: .systemBackground),
                    Theme.providerTint(.claude).opacity(0.16),
                    Theme.providerTint(.opencodeGo).opacity(0.14)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 16) {
                Spacer(minLength: 32)

                ZStack {
                    Circle()
                        .fill(.ultraThinMaterial)
                        .frame(width: 88, height: 88)
                    Image(systemName: gate.symbolName)
                        .font(.system(size: 38, weight: .semibold))
                        .foregroundStyle(.tint)
                }

                Text("TokenGauge")
                    .font(.largeTitle.bold())
                Text(String(localized: "额度仪表盘已锁定"))
                    .font(.headline)
                    .foregroundStyle(.secondary)
                Text(String(localized: "使用\(gate.biometryLabel)解锁后查看账号与额度。"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                if let message = gate.errorMessage {
                    Label(message, systemImage: "exclamationmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                        .padding(.top, 4)
                }

                Spacer(minLength: 40)

                VStack(spacing: 10) {
                    Button {
                        Task { await gate.unlock() }
                    } label: {
                        HStack(spacing: 8) {
                            if gate.isAuthenticating {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Image(systemName: gate.symbolName)
                            }
                            Text(String(localized: "使用\(gate.biometryLabel)解锁"))
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(gate.isAuthenticating)
                    .accessibilityIdentifier("unlock-button")

                    if !gate.canEvaluate {
                        Text(String(localized: "设备尚未设置生物识别或密码。"))
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }

                    Text(String(localized: "凭证只保存在本机 Keychain"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: 520)
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
}
