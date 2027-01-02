// MailCore2's web version (Sources/MailCore2): what OldOS's Mail app does without a server is
// real (index sets, addresses, building and parsing messages, archiving them), and what needs
// the server ends in MailCore's connection error, as on a device with no network.
import MailCore2
import Testing
#if os(WASI)
import WebFoundationFormats
#endif

@Suite struct MailCore2Tests {
    @Test func indexSetsMergeRangesAndSpellIMAPSets() {
        let uids: MCOIndexSet = MCOIndexSet(range: MCORangeMake(1, 4))  // 1...5
        uids.add(9)
        uids.add(6)
        #expect(uids.count() == 7)
        #expect(uids.description == "1:6,9")
        #expect(uids.contains(3) && !uids.contains(7))
        uids.remove(MCORange(location: 3, length: 1))
        #expect(uids.description == "1:2,5:6,9")
        var seen: [UInt64] = []
        uids.enumerateIndexes { seen.append($0) }
        #expect(seen == [1, 2, 5, 6, 9])
        #expect(MCOIndexSet(range: MCORange(location: 42, length: 0)).count() == 1)
    }

    @Test func addressesParseFromHeaderValues() {
        let addresses = MCOAddress.addresses(withRFC822String: "\"Doe, Jane\" <jane@example.org>, bob@example.com")
        #expect(addresses.count == 2)
        #expect(addresses[0].displayName == "Doe, Jane")
        #expect(addresses[0].mailbox == "jane@example.org")
        #expect(addresses[1].mailbox == "bob@example.com")
        #expect(MCOAddress(displayName: "Zoë", mailbox: "zoe@example.org").rfc822String().hasPrefix("=?utf-8?B?"))
        #expect(MCOAddress(displayName: "Doe, Jane", mailbox: "j@x.org").nonEncodedRFC822String() == "\"Doe, Jane\" <j@x.org>")
    }

    @Test func aBuiltMessageParsesBack() throws {
        let builder = MCOMessageBuilder()
        builder.header.from = MCOAddress(displayName: "Steve", mailbox: "steve@example.org")
        builder.header.to = ["tim@example.org", "phil@example.org"].map { MCOAddress(mailbox: $0) }
        builder.header.subject = "Résumé attached"
        builder.textBody = "Hello\nthere"
        builder.htmlBody = "<p>Hello <b>there</b></p>"
        builder.addAttachment(MCOAttachment(data: Data([0, 1, 2, 255]), filename: "bytes.bin"))

        let parser = MCOMessageParser(data: builder.data())
        #expect(parser.header.subject == "Résumé attached")
        #expect(parser.header.from.displayName == "Steve")
        #expect(parser.header.to!.map { $0.mailbox ?? "" } == ["tim@example.org", "phil@example.org"])
        #expect(parser.header.messageID == builder.header.messageID)
        #expect(parser.plainTextBodyRendering() == "Hello\nthere")
        #expect(parser.htmlBodyRendering() == "<p>Hello <b>there</b></p>")
        let attachments = parser.attachments().compactMap { $0 as? MCOAttachment }
        #expect(attachments.count == 1)
        #expect(attachments.first?.filename == "bytes.bin")
        #expect(attachments.first?.data == Data([0, 1, 2, 255]))
    }

    @Test func aPlainMessageWithEncodedWordsAndQuotedPrintableParses() {
        let text = """
        From: =?utf-8?Q?Andr=C3=A9?= <andre@example.org>\r
        Subject: =?utf-8?B?SGVsbG8=?= =?utf-8?B?IHdvcmxk?=\r
        Date: Tue, 4 Mar 2008 10:00:00 +0000\r
        Content-Type: text/plain; charset=utf-8\r
        Content-Transfer-Encoding: quoted-printable\r
        \r
        Caf=C3=A9 au l=\r
        ait\r
        """
        let parser = MCOMessageParser(data: Data(text.utf8))
        #expect(parser.header.from.displayName == "André")
        #expect(parser.header.subject == "Hello world")
        #expect(parser.header.date == Date(timeIntervalSince1970: 1_204_624_800))
        #expect(parser.plainTextBodyRendering()!.hasPrefix("Café au lait"))
        #expect(parser.htmlBodyRendering()!.hasPrefix("Café au lait"))
    }

    @Test func messagesArchiveAndUnarchive() throws {
        let message = MCOIMAPMessage()
        message.uid = 1234
        message.flags = [.seen, .flagged]
        message.header.subject = "Lunch?"
        message.header.from = MCOAddress(displayName: "Woz", mailbox: "woz@example.org")
        message.header.to = [MCOAddress(mailbox: "steve@example.org")]
        // OldOS keeps its inbox as an archive of its messages and reads it back unsecured.
        let data = try NSKeyedArchiver.archivedData(withRootObject: [message], requiringSecureCoding: false)
        let unarchiver = try NSKeyedUnarchiver(forReadingFrom: data)
        unarchiver.requiresSecureCoding = false
        let back = try #require(unarchiver.decodeObject(forKey: NSKeyedArchiveRootObjectKey) as? [MCOIMAPMessage])
        #expect(back.count == 1)
        #expect(back[0].uid == 1234)
        #expect(back[0].flags == [.seen, .flagged])
        #expect(back[0].header.subject == "Lunch?")
        #expect(back[0].header.from.mailbox == "woz@example.org")
        #expect(back[0].header.to.first?.mailbox == "steve@example.org")
    }

    /// MailCore's headers carry no nullability, so Swift sees its operations, folders and
    /// renderings as implicitly unwrapped: apps chain `op?.start`, pass a `String?` folder and set
    /// a fetch's one-argument item progress, as OldOS's mail code does.
    @Test func operationsHaveTheShapesSwiftSeesFromMailCore() async {
        let session = MCOIMAPSession()
        session.dispatchQueue = DispatchQueue(label: "mailcore-shapes")
        let folder: String? = "INBOX"
        let op = session.fetchMessagesOperation(withFolder: folder, requestKind: .headers, uids: MCOIndexSet(range: MCORangeMake(1, 5)))
        op?.progress = { (current: UInt32) in _ = current }
        let info = session.folderInfoOperation(folder)
        let content = session.fetchMessageOperation(withFolder: folder, uid: 1)
        content?.progress = { (current: UInt32, maximum: UInt32) in _ = (current, maximum) }
        let failed: Bool = await withCheckedContinuation { done in
            info?.start { error, folderInfo in done.resume(returning: error != nil && folderInfo == nil) }
        }
        #expect(failed)
        let disconnected: Bool = await withCheckedContinuation { done in
            session.disconnectOperation().start { error in done.resume(returning: error != nil) }
        }
        #expect(disconnected)
        let html = MCOMessageBuilder().htmlRendering(with: nil)
        #expect(html != nil)
        // Factories and data Swift sees as implicitly unwrapped, which OldOS checks with `guard let`.
        guard let range = MCOIndexSet(range: MCORange(location: 1, length: 2)), let one = MCOIndexSet(index: 7),
              let data = MCOMessageBuilder().data() else { Issue.record("a factory gave nil"); return }
        #expect(range.count() == 3 && one.count() == 1 && !data.isEmpty)
    }

    @Test func serverOperationsEndWithTheConnectionError() async {
        let session = MCOIMAPSession()
        session.hostname = "imap.example.org"
        session.port = 993
        session.connectionType = .TLS
        session.authType = .xoAuth2
        session.dispatchQueue = DispatchQueue(label: "mailcore-test")
        let operation: MCOIMAPFetchMessagesOperation = session.fetchMessagesOperation(withFolder: "INBOX", requestKind: [.headers, .flags],
                                                       uids: MCOIndexSet(range: MCORangeMake(1, 50)))
        let error: NSError? = await withCheckedContinuation { done in
            operation.start { failure, messages, _ in
                #expect(messages == nil)
                done.resume(returning: failure as? NSError)
            }
        }
        #expect(error?.domain == MCOErrorDomain)
        #expect(error?.code == MCOErrorCode.connection.rawValue)
        #expect((error?.userInfo[NSUnderlyingErrorKey] as? NSError)?.domain == NSPOSIXErrorDomain)

        let smtp = MCOSMTPSession()
        smtp.dispatchQueue = DispatchQueue(label: "mailcore-smtp-test")
        let sent: NSError? = await withCheckedContinuation { done in
            smtp.sendOperation(with: Data("Subject: hi\r\n\r\nhi".utf8)).start { failure in done.resume(returning: failure as? NSError) }
        }
        #expect(sent?.code == MCOErrorCode.connection.rawValue)
    }
}
