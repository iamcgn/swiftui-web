// MediaPlayer's music library and music players are stubs only in a browser and the desktop app
// (Sources/MediaPlayer/MediaPlayer.swift), which have no device music library and no Music app:
// each answers as before (denied, empty, stopped) and warns once in the console. The Now Playing
// and remote command centres are not stubs.
import Testing
import MediaPlayer
import WebFoundation

@Suite(.serialized) struct MediaPlayerStubTests {
    @Test @MainActor func theLibraryAndThePlayersWarn() {

        // The library.
        #expect(MPMediaLibrary.authorizationStatus() == .denied)
        #expect(_WebStub.hasWarned("MPMediaLibrary.authorizationStatus()"))
        var status: MPMediaLibraryAuthorizationStatus?
        MPMediaLibrary.requestAuthorization { status = $0 }
        #expect(status == .denied)
        #expect(_WebStub.hasWarned("MPMediaLibrary.requestAuthorization(_:)"))
        let library = MPMediaLibrary.default()
        library.beginGeneratingLibraryChangeNotifications()
        library.endGeneratingLibraryChangeNotifications()
        #expect(_WebStub.hasWarned("MPMediaLibrary.beginGeneratingLibraryChangeNotifications()"))
        var added: [MPMediaEntity]?
        var addError: (any Error)?
        library.addItem(withProductID: "1440857781") { entities, error in
            added = entities
            addError = error
        }
        #expect(added?.isEmpty == true && (addError as? MPError)?.code == .permissionDenied)
        #expect(_WebStub.hasWarned("MPMediaLibrary.addItem(withProductID:completionHandler:)"))
        var playlist: MPMediaPlaylist?
        var playlistError: (any Error)?
        library.getPlaylist(with: UUID(), creationMetadata: nil) { found, error in
            playlist = found
            playlistError = error
        }
        #expect(playlist == nil && (playlistError as? MPError)?.code == .permissionDenied)
        #expect(_WebStub.hasWarned("MPMediaLibrary.getPlaylist(with:creationMetadata:completionHandler:)"))

        // A playlist can't be written to.
        let list = MPMediaPlaylist(items: [])
        var listErrors: [MPError.Code] = []
        list.addItem(withProductID: "1440857781") { error in if let code = (error as? MPError)?.code { listErrors.append(code) } }
        #expect(_WebStub.hasWarned("MPMediaPlaylist.addItem(withProductID:completionHandler:)"))
        list.add([]) { error in if let code = (error as? MPError)?.code { listErrors.append(code) } }
        #expect(listErrors == [.permissionDenied, .permissionDenied])
        #expect(_WebStub.hasWarned("MPMediaPlaylist.add(_:completionHandler:)"))

        // Queries find nothing.
        let songs = MPMediaQuery.songs()
        #expect(songs.items?.isEmpty == true)
        #expect(_WebStub.hasWarned("MPMediaQuery.items"))
        #expect(songs.collections?.isEmpty == true)
        #expect(_WebStub.hasWarned("MPMediaQuery.collections"))

        // The players play nothing.
        #expect(MPMusicPlayerController.systemMusicPlayer === MPMusicPlayerController.systemMusicPlayer)
        #expect(_WebStub.hasWarned("MPMusicPlayerController.systemMusicPlayer"))
        let player = MPMusicPlayerController()
        player.setQueue(with: ["1440857781"])
        #expect(player.nowPlayingItem == nil && player.indexOfNowPlayingItem == NSNotFound)
        #expect(_WebStub.hasWarned("MPMusicPlayerController.setQueue(with:)"))
        player.prepareToPlay()
        #expect(!player.isPreparedToPlay)
        #expect(_WebStub.hasWarned("MPMusicPlayerController.prepareToPlay()"))
        var prepareError: (any Error)?
        player.prepareToPlay { prepareError = $0 }
        #expect((prepareError as? MPError)?.code == .notSupported)
        #expect(_WebStub.hasWarned("MPMusicPlayerController.prepareToPlay(completionHandler:)"))
        player.play()
        #expect(player.playbackState == .stopped)
        #expect(_WebStub.hasWarned("MPMusicPlayerController.play()"))
        #expect(_WebStub.hasWarned("MPMediaLibrary.authorizationStatus()"))
    }

    @Test func theAsyncAuthorizationWarnsToo() async {
        #expect(await MPMediaLibrary.requestAuthorization() == .denied)
        #expect(_WebStub.hasWarned("MPMediaLibrary.requestAuthorization(_:)"))
        #expect(_WebStub.hasWarned("MPMediaLibrary.requestAuthorization(_:)"))
    }
}
