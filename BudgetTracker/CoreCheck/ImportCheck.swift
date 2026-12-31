import Foundation

private func statement(_ csv: String) -> Statement? { try? StatementReader.read(csv: Data(csv.utf8)) }

private let revolut = """
Type,Product,Started Date,Completed Date,Description,Amount,Fee,Currency,State,Balance
TOPUP,Current,2026-11-02 09:10:00,2026-11-02 09:10:05,Top-Up by *0000,200.00,0.00,EUR,COMPLETED,200.00
CARD_PAYMENT,Current,2026-11-03 12:30:00,2026-11-05 08:00:00,Carrefour,-23.40,0.00,EUR,COMPLETED,176.60
CARD_PAYMENT,Current,2026-11-04 08:30:00,2026-11-05 08:00:00,"Bistro, Sample",-2.50,0.00,EUR,COMPLETED,174.10
CARD_PAYMENT,Current,2026-11-04 09:30:00,2026-11-05 08:00:00,"Bistro, Sample",-2.50,0.00,EUR,COMPLETED,171.60
ATM,Current,2026-11-05 09:30:00,2026-11-05 09:30:00,Cash at Sample Bank,-50.00,1.00,EUR,COMPLETED,120.60
TRANSFER,Current,2026-11-06 09:30:00,2026-11-06 09:30:00,To Paul,-10.00,0.00,EUR,COMPLETED,110.60
CARD_PAYMENT,Current,2026-11-07 09:30:00,,Garage,-60.00,0.00,EUR,REVERTED,
CARD_PAYMENT,Current,2026-11-08 09:30:00,2026-11-08 09:30:00,Shop,-5.00,0.00,USD,COMPLETED,10.00
"""

func importChecks() {
    // Revolut
    guard let r = statement(revolut) else { return check("Revolut file is read", false) }
    check("Revolut account", r.account == .revolut)
    check("Revolut lines, with the fee on its own", r.lines.count == 7)
    check("Revolut leaves out reverted and dollars", r.leftOut.count == 2)
    check("Revolut uses the purchase day", r.lines.count > 1 && r.lines[1].day == Day(2026, 11, 3))
    check("quoted comma", r.lines.contains { $0.name == "Bistro, Sample" })

    var data = AppData()
    let first = data.add(r, at: base)
    check("all lines are new", first.added.count == 7 && first.matched.isEmpty)
    let november = MonthSummary(BudgetMonth(year: 2026, month: 11), in: data)
    check("November spending", november.spent == 2340 + 250 + 250 + 100 + 1000)
    check("a top-up is not income", november.income == 0)
    check("withdrawal goes to cash", data.cashLeft == 5000)
    check("a transfer to a person is asked", data.toReview.contains { $0.name == "To Paul" })
    let before = data
    let again = data.add(r, at: base)
    check("importing twice adds nothing", data == before && again.alreadySaved == 7)
    data.undoImport(data.imports![0].id)
    check("undo removes everything", data.transactions.isEmpty && data.imports == [])

    let french = revolut.replacingOccurrences(of: "Type,Product,Started Date,Completed Date,Description,Amount,Fee,Currency,State,Balance",
                                              with: "Type,Produit,Date de début,Date de fin,Description,Montant,Frais,Devise,État,Solde")
        .replacingOccurrences(of: "Current", with: "Actuel").replacingOccurrences(of: "COMPLETED", with: "TERMINÉ")
    check("French titles give the same lines", statement(french)?.lines == r.lines)

    // Matching with earlier entries
    var mixed = AppData()
    Capture.add(ReceivedText(title: "Carrefour", message: "Vous avez payé 23,40 € à Carrefour\nSolde EUR : 77,77 €"),
                at: base, day: Day(2026, 11, 3), to: &mixed)
    mixed.save(Transaction(day: Day(2026, 11, 4), name: "Coffee", amount: 250, direction: .out, account: .revolut, categoryID: "food", source: .manual))
    mixed.save(Transaction(day: Day(2026, 11, 6), name: "Paul", amount: 1000, direction: .out, account: .cash, categoryID: "food", source: .manual))
    let kept = mixed
    let report = mixed.add(r, at: base)
    check("captured and typed payments are matched once each", report.matched.count == 2 && report.added.count == 5)
    check("a match keeps the category", mixed.transactions.first { $0.name == "Coffee" }?.categoryID == "food")
    check("no double counting", MonthSummary(BudgetMonth(year: 2026, month: 11), in: mixed).spent == 2340 + 250 + 250 + 100 + 1000 + 1000)
    mixed.undoImport(mixed.imports![0].id)
    check("undo gives back earlier payments", mixed.transactions == kept.transactions)

    // SG, with invented lines in the layout of older exports
    let sgText = """
    ="0000000001";01/11/2026;30/11/2026;

    Date de l'opération;Libellé;Détail de l'écriture;Montant de l'opération;Devise
    05/11/2026;CARTE X0000;CARTE X0000 03/11 LIDL 0000;-1 234,50;EUR
    06/11/2026;CARTE X0000;CARTE X0000 05/11 REVOLUT 0000;-200,00;EUR
    07/11/2026;VIR PERM;VIR PERM POUR: LIVRET A SAMPLE;-300,00;EUR
    27/11/2026;VIR RECU;VIR RECU DE: SAMPLE COMPANY MOTIF: SALAIRE NOVEMBRE;2000,00;EUR
    28/11/2026;VIR RECU;VIR RECU DE: ALEX SAMPLE MOTIF: COURSES;12,00;EUR
    02/01/2027;CARTE X0000;CARTE X0000 30/12 SAMPLE SHOP;-3,00;EUR
    31/02/2026;BAD;BAD;-1,00;EUR
    """
    let windows = sgText.replacingOccurrences(of: "\n", with: "\r\n").data(using: .windowsCP1252)!
    guard let sg = try? StatementReader.read(csv: windows) else { return check("SG file is read", false) }
    check("SG account and lines", sg.account == .sg && sg.lines.count == 6 && sg.leftOut.count == 1)
    check("SG card day and name", sg.lines[0].day == Day(2026, 11, 3) && sg.lines[0].name == "LIDL 0000" && sg.lines[0].amount == 123_450)
    check("SG card day over new year", sg.lines[5].day == Day(2026, 12, 30))
    check("SG transfer name", sg.lines[4].name == "ALEX SAMPLE")
    var sgData = AppData()
    let sgReport = sgData.add(sg, at: base)
    check("SG categories", sgReport.added.map(\.categoryID) == ["groceries", "transfer", "savings", "income", "unsorted-in", "uncategorised"])
    let s = MonthSummary(BudgetMonth(year: 2026, month: 11), in: sgData)
    check("SG month", s.spent == 123_450 && s.income == 200_000 && s.movedToSavings == 30_000)

    // Not statements
    check("a random file is refused", statement("hello\nworld") == nil)
    check("an empty file is refused", statement("") == nil)
    check("titles alone are refused", statement("Date,Description,Amount") == nil)
    check("debit and credit columns", statement("Date;Libellé;Débit;Crédit\n05/11/2026;A;3,00;\n06/11/2026;B;;4,00")?.lines.map(\.direction) == [.out, .in])
    for (text, cents) in [("-12.50", -1250), ("-1 234,56", -123_456), ("1.234,56", 123_456), ("+3", 300), ("\u{2212}2,5 €", -250)] as [(String, Int)] {
        check("amount \(text)", StatementReader.signedCents(text) == cents)
    }
    check("not amounts", StatementReader.signedCents("abc") == nil && StatementReader.signedCents("") == nil && StatementReader.signedCents("-") == nil)

    // Files saved by the first version have none of the new fields.
    let old = #"{"version":1,"transactions":[],"setAside":[],"rules":{},"calendar":{"usualDay":1,"changed":{}},"dinarsPerEuro":"3.40"}"#
    check("older data still opens", (try? JSONDecoder().decode(AppData.self, from: Data(old.utf8))) != nil)
}
