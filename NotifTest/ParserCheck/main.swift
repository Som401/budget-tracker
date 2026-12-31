import Foundation
var bad = 0
func t(_ s: String, _ a: String?, _ c: String?, _ d: MoneyDirection, has: String? = nil, hides: String? = nil) {
    let p = NotificationParser.parse(s)
    let ok = p.amount == a.map { Decimal(string: $0)! } && p.currency == c && p.direction == d
        && (has.map(p.safeText.contains) ?? true) && !(hides.map(p.safeText.contains) ?? false)
    if !ok { bad += 1 }
    print(ok ? "ok  " : "FAIL", s.debugDescription, "=>", p)
}
let n = "\u{00A0}", nn = "\u{202F}"
t("Google\n⚒️ Vous avez payé 2,35\(n)€ (2,49\(n)$US) à Google\nSolde EUR\(n): 77,77\(n)€", "2.35", "EUR", .moneyOut, has: "Solde EUR", hides: "77,77")
t("Google\n⚒️ Vous avez payé 2,35 € (2,49 $US) à Google Solde EUR : 77,77 €", "2.35", "EUR", .moneyOut, hides: "77,77")
t("Karim\nKarim vous a envoyé 1,00 €", "1", "EUR", .moneyIn)
t("Karim\nVous avez reçu 1 € de Karim\nSolde EUR : 1\(nn)234,56 €", "1", "EUR", .moneyIn, hides: "234,56")
t("Karim\nVous a envoyé 1 €", "1", "EUR", .moneyIn)
t("Karim\nVous avez envoyé 5 € à Karim", "5", "EUR", .moneyOut)
t("Karim\n+1,00 €", "1", "EUR", .moneyIn)
t("Karim\n\u{2212}1,00 €", "1", "EUR", .moneyOut)
t("Karim\nKarim sent you €1.00", "1", "EUR", .moneyIn)
t("Transfer\nYou received €1,234.50 from Karim. EUR balance: €88.88", "1234.5", "EUR", .moneyIn, hides: "88.88")
t("Karim\nVous avez rec\u{0327}u 1 €", "1", "EUR", .moneyIn)
t("Google\nPaiement de 2,35 € refusé", "2.35", "EUR", .notCounted)
t("Karim\nKarim vous demande 10 €", "10", "EUR", .notCounted)
t("Amazon\nVous avez été remboursé de 12,30 € par Amazon", "12.3", "EUR", .moneyIn)
t("Loyer\nVous avez payé 1\(nn)250,00 € à X", "1250", "EUR", .moneyOut)
t("Shop\nVous avez payé 12,500 TND (3,70 €) à Shop", "12.5", "TND", .moneyOut)
t("Shop\nVous avez payé 300 SEK (26,10 €) à Shop", "300", "SEK", .moneyOut)
t("Shop\nVous avez payé 12,500 DT (3,70 €) à Shop", "12.5", "TND", .moneyOut)
t("Nouveau mouvement\n1,00 € Karim", "1", "EUR", .unknown)
t("Votre solde a été crédité de 1,00 €", "1", "EUR", .moneyIn)
t("Revolut\nVotre code est 123456", nil, nil, .unknown, hides: "123456")
t("Revolut\nVotre code est 123-456", nil, nil, .unknown, hides: "123-456")
t("Revolut\nCode 987654 pour payer 20,00 € à Shop", "20", "EUR", .unknown, hides: "987654")
t("Revolut\nCode : 987654. Paiement 20,00 €", "20", "EUR", .unknown, hides: "987654")
t("", nil, nil, .unknown)
// Not transactions, even with an amount. The wording is guessed, not copied from Revolut.
t("Solde faible\nVotre solde est inférieur à 30 €", "30", "EUR", .notCounted)
t("Budget\nIl vous reste moins de 30 € sur votre budget", "30", "EUR", .notCounted)
t("Votre budget est passé en dessous de 30 €", "30", "EUR", .notCounted)
t("Low balance\nYour balance is below €30", "30", "EUR", .notCounted)
t("Gagnez 200 €\nInvitez un ami et recevez 200 €", "200", "EUR", .notCounted)
t("Invitez vos amis\nVous gagnerez 60 € par ami quand il aura payé 10 €", "60", "EUR", .notCounted)
t("Offre\nVous avez reçu une offre : gagnez jusqu’à 100 €", "100", "EUR", .notCounted)
t("Invite friends\nEarn €60 when your friend has spent €10", "60", "EUR", .notCounted)
t("+200 € pour vous\nParrainez un ami", "200", "EUR", .notCounted)
t("Récapitulatif\nVous avez dépensé 300 € ce mois-ci", "300", "EUR", .notCounted)
t("Summary\nYou've spent €300 this month", "300", "EUR", .notCounted)
t("Info\nNouveaux tarifs dès 3,99 €", "3.99", "EUR", .unknown)
t("Revolut\nDécouvrez nos nouveautés", nil, nil, .unknown)
// Real money that resembles the messages above.
t("Budget\nVous avez payé 50,00 € à Budget", "50", "EUR", .moneyOut)
t("Revolut\nVous avez reçu 60 € de récompense pour votre invitation", "60", "EUR", .moneyIn)
t("Google\n⚒️ Paid €2.35 at Google", "2.35", "EUR", .moneyOut)
t("Karim\n1,00 € reçu de Karim", "1", "EUR", .moneyIn)

func r(_ title: String?, _ message: String?, _ whole: String?, _ expected: String) {
    let got = ReceivedText(title: title, message: message, whole: whole).combined
    if got != expected { bad += 1; print("FAIL received", got.debugDescription, "expected", expected.debugDescription) }
}
r("Karim", "+1 €", nil, "Karim\n+1 €")
r(nil, "+1 €", nil, "+1 €")
r(nil, nil, "Karim\n+1 €", "Karim\n+1 €")
r("Karim", " ", "ignored", "Karim")
r("", " ", "Karim\n+1 €", "Karim\n+1 €")
r(nil, nil, nil, "")
t("Vous avez payé 2,35 € à Google\nSolde EUR : 77,77 €", "2.35", "EUR", .moneyOut, hides: "77,77")
print(bad == 0 ? "ALL PASS" : "\(bad) FAILED"); exit(bad == 0 ? 0 : 1)
