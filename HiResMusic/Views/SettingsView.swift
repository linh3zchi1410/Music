import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var library: LibraryStore

    @State private var isTestingSubsonic = false
    @State private var subsonicTestMessage: String?
    @State private var showClearConfirm = false

    var body: some View {
        NavigationView {
            Form {
                // Audio & Lyrics Preferences
                Section(header: Text("Chất lượng âm thanh & Lời nhạc")) {
                    Picker("Chất lượng tải mặc định", selection: $library.settings.preferredQuality) {
                        ForEach(PreferredQuality.allCases) { quality in
                            Text(quality.rawValue).tag(quality)
                        }
                    }
                    .onChange(of: library.settings.preferredQuality) { _ in
                        library.saveSettings()
                    }

                    Toggle("Tự động tìm lời đồng bộ (LRCLIB)", isOn: $library.settings.autoFetchLyrics)
                        .onChange(of: library.settings.autoFetchLyrics) { _ in
                            library.saveSettings()
                        }
                }

                // Subsonic / Navidrome / Jellyfin Personal Server
                Section(
                    header: Text("Máy chủ Subsonic / Navidrome cá nhân"),
                    footer: Text("Kết nối thư viện FLAC Lossless tự host của bạn (Navidrome, Airsonic, Gonic, Subsonic) để nghe online và tải offline mọi lúc.")
                ) {
                    Toggle("Bật nguồn Subsonic", isOn: $library.settings.subsonic.isEnabled)
                        .onChange(of: library.settings.subsonic.isEnabled) { _ in
                            library.saveSettings()
                        }

                    if library.settings.subsonic.isEnabled {
                        TextField("URL máy chủ (vd: https://music.domain.com)", text: $library.settings.subsonic.serverURL)
                            .keyboardType(.URL)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                        TextField("Tên đăng nhập", text: $library.settings.subsonic.username)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                        SecureField("Mật khẩu", text: $library.settings.subsonic.password)

                        Picker("Chất lượng phát trực tuyến", selection: $library.settings.subsonic.preferredBitrate) {
                            Text("Gốc (FLAC Lossless)").tag(0)
                            Text("320 kbps MP3").tag(320)
                            Text("192 kbps MP3").tag(192)
                            Text("128 kbps MP3").tag(128)
                        }
                        .onChange(of: library.settings.subsonic.preferredBitrate) { _ in
                            library.saveSettings()
                        }

                        Button {
                            library.saveSettings()
                            Task { await testSubsonic() }
                        } label: {
                            HStack {
                                if isTestingSubsonic {
                                    ProgressView()
                                        .padding(.trailing, 6)
                                }
                                Text("Lưu & Kiểm tra kết nối")
                            }
                        }

                        if let msg = subsonicTestMessage {
                            Text(msg)
                                .font(.caption)
                                .foregroundColor(msg.contains("thành công") ? .green : .red)
                        }
                    }
                }

                // Jamendo Creative Commons API
                Section(
                    header: Text("Jamendo Creative Commons (Tùy chọn)"),
                    footer: Text("Đăng ký Client ID miễn phí tại devportal.jamendo.com để mở khóa thêm hàng trăm nghìn bài hát Creative Commons.")
                ) {
                    TextField("Jamendo Client ID", text: $library.settings.jamendoClientId)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        .onChange(of: library.settings.jamendoClientId) { _ in
                            library.saveSettings()
                        }
                }

                // Offline Storage
                Section(header: Text("Bộ nhớ Offline")) {
                    HStack {
                        Text("Dung lượng đã lưu")
                        Spacer()
                        Text(library.totalOfflineStorageFormatted())
                            .foregroundColor(.secondary)
                    }

                    Button(role: .destructive) {
                        showClearConfirm = true
                    } label: {
                        Text("Xóa toàn bộ tệp Offline (\(library.downloadedTracks.count) tệp)")
                    }
                    .disabled(library.downloadedTracks.isEmpty)
                }

                // App Information
                Section(header: Text("Thông tin ứng dụng")) {
                    HStack {
                        Text("Tên ứng dụng")
                        Spacer()
                        Text("HiRes Music")
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text("Phiên bản")
                        Spacer()
                        Text("1.0.0 (TrollStore Ready)")
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text("Nguồn nhạc tích hợp")
                        Spacer()
                        Text("iTunes Search, Radio 24/7, Subsonic")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                Section {
                    Spacer().frame(height: 60)
                }
                .listRowBackground(Color.clear)
            }
            .navigationTitle("Cài đặt")
            .confirmationDialog(
                "Xóa toàn bộ tệp Offline?",
                isPresented: $showClearConfirm,
                titleVisibility: .visible
            ) {
                Button("Xóa tất cả", role: .destructive) {
                    library.clearAllDownloads()
                }
                Button("Hủy", role: .cancel) {}
            } message: {
                Text("Các bài hát và video đã tải về máy sẽ bị xóa khỏi bộ nhớ thiết bị.")
            }
        }
        .navigationViewStyle(.stack)
    }

    private func testSubsonic() async {
        isTestingSubsonic = true
        subsonicTestMessage = nil
        let ok = await MusicSourceService.shared.testSubsonicConnection(config: library.settings.subsonic)
        subsonicTestMessage = ok
            ? "Kết nối máy chủ Subsonic thành công!"
            : "Không thể kết nối. Kiểm tra lại URL, tài khoản và mật khẩu."
        isTestingSubsonic = false
    }
}
