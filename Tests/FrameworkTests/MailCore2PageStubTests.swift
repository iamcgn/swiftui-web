// Talking to a mail server is a stub only in a page (Sources/MailCore2/Sessions.swift): each
// IMAP and SMTP operation still ends with MailCore's connection error, as before, and its class's
// `start(_:)` warns once in the console.
import MailCore2
import Testing
import WebFoundation

@Suite struct MailCore2PageStubTests {
    @Test func imapOperationsEndWithTheConnectionErrorAndWarn() async {
        let session = MCOIMAPSession()
        session.hostname = "imap.example.org"
        session.dispatchQueue = DispatchQueue(label: "mailcore-page-stub-imap")
        let uids = MCOIndexSet(range: MCORangeMake(1, 4))
        let connection = MCOErrorCode.connection.rawValue

        let connect: Int? = await withCheckedContinuation { done in
            session.connectOperation().start { done.resume(returning: ($0 as? NSError)?.code) }
        }
        #expect(connect == connection)
        #expect(_WebStub.hasWarned("MCOIMAPOperation.start(_:)"))

        let idle: Int? = await withCheckedContinuation { done in
            session.idleOperation(withFolder: "INBOX", lastKnownUID: 1).start { done.resume(returning: ($0 as? NSError)?.code) }
        }
        #expect(idle == connection)
        #expect(_WebStub.hasWarned("MCOIMAPIdleOperation.start(_:)"))

        let info: Int? = await withCheckedContinuation { done in
            session.folderInfoOperation("INBOX").start { error, _ in done.resume(returning: (error as? NSError)?.code) }
        }
        #expect(info == connection)
        #expect(_WebStub.hasWarned("MCOIMAPFolderInfoOperation.start(_:)"))

        let status: Int? = await withCheckedContinuation { done in
            session.folderStatusOperation("INBOX").start { error, _ in done.resume(returning: (error as? NSError)?.code) }
        }
        #expect(status == connection)
        #expect(_WebStub.hasWarned("MCOIMAPFolderStatusOperation.start(_:)"))

        let folders: Int? = await withCheckedContinuation { done in
            session.fetchAllFoldersOperation().start { error, _ in done.resume(returning: (error as? NSError)?.code) }
        }
        #expect(folders == connection)
        #expect(_WebStub.hasWarned("MCOIMAPFetchFoldersOperation.start(_:)"))

        let messages: Int? = await withCheckedContinuation { done in
            session.fetchMessagesOperation(withFolder: "INBOX", requestKind: [.headers], uids: uids).start { error, _, _ in
                done.resume(returning: (error as? NSError)?.code)
            }
        }
        #expect(messages == connection)
        #expect(_WebStub.hasWarned("MCOIMAPFetchMessagesOperation.start(_:)"))

        let content: Int? = await withCheckedContinuation { done in
            session.fetchMessageOperation(withFolder: "INBOX", uid: 1).start { error, _ in done.resume(returning: (error as? NSError)?.code) }
        }
        #expect(content == connection)
        #expect(_WebStub.hasWarned("MCOIMAPFetchContentOperation.start(_:)"))

        let parsed: Int? = await withCheckedContinuation { done in
            session.fetchParsedMessageOperation(withFolder: "INBOX", uid: 1).start { error, _ in done.resume(returning: (error as? NSError)?.code) }
        }
        #expect(parsed == connection)
        #expect(_WebStub.hasWarned("MCOIMAPFetchParsedContentOperation.start(_:)"))

        let copied: Int? = await withCheckedContinuation { done in
            session.copyMessagesOperation(withFolder: "INBOX", uids: uids, destFolder: "Archive").start { error, _ in
                done.resume(returning: (error as? NSError)?.code)
            }
        }
        #expect(copied == connection)
        #expect(_WebStub.hasWarned("MCOIMAPCopyMessagesOperation.start(_:)"))

        let moved: Int? = await withCheckedContinuation { done in
            session.moveMessagesOperation(withFolder: "INBOX", uids: uids, destFolder: "Archive").start { error, _ in
                done.resume(returning: (error as? NSError)?.code)
            }
        }
        #expect(moved == connection)
        #expect(_WebStub.hasWarned("MCOIMAPMoveMessagesOperation.start(_:)"))

        let appended: Int? = await withCheckedContinuation { done in
            session.appendMessageOperation(withFolder: "Sent", messageData: Data("Subject: hi\r\n\r\nhi".utf8), flags: .seen).start { error, _ in
                done.resume(returning: (error as? NSError)?.code)
            }
        }
        #expect(appended == connection)
        #expect(_WebStub.hasWarned("MCOIMAPAppendMessageOperation.start(_:)"))

        let searched: Int? = await withCheckedContinuation { done in
            session.searchExpressionOperation(withFolder: "INBOX", expression: .searchAll()).start { error, _ in
                done.resume(returning: (error as? NSError)?.code)
            }
        }
        #expect(searched == connection)
        #expect(_WebStub.hasWarned("MCOIMAPSearchOperation.start(_:)"))

        let rendered: Int? = await withCheckedContinuation { done in
            session.plainTextRenderingOperation(with: MCOIMAPMessage(), folder: "INBOX").start { text, error in
                done.resume(returning: text == nil ? (error as? NSError)?.code : nil)
            }
        }
        #expect(rendered == connection)
        #expect(_WebStub.hasWarned("MCOIMAPMessageRenderingOperation.start(_:)"))
    }

    @Test func smtpSendEndsWithTheConnectionErrorAndWarns() async {
        let smtp = MCOSMTPSession()
        smtp.hostname = "smtp.example.org"
        smtp.dispatchQueue = DispatchQueue(label: "mailcore-page-stub-smtp")
        let sent: Int? = await withCheckedContinuation { done in
            smtp.sendOperation(with: Data("Subject: hi\r\n\r\nhi".utf8)).start { done.resume(returning: ($0 as? NSError)?.code) }
        }
        #expect(sent == MCOErrorCode.connection.rawValue)
        #expect(_WebStub.hasWarned("MCOSMTPOperation.start(_:)"))
    }
}
