import Foundation

/// Picks a category: the person's own choice first, then common shops, otherwise none.
enum Categoriser {
    static func key(_ name: String) -> String {
        let folded = name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        return folded.split { !$0.isLetter && !$0.isNumber }
            .filter { !$0.allSatisfy(\.isNumber) }  // shop numbers change from one branch to another
            .joined(separator: " ")
    }

    /// The category of a shop. People are never looked up here: see `Capture`.
    static func shop(_ name: String, rules: [String: String]) -> Category? {
        let key = key(name)
        guard !key.isEmpty else { return nil }
        if let id = rules[key] { return Category.with(id: id) }
        let words = " " + key + " "
        return shops.first { words.contains(" " + $0.word + " ") }.map { Category.with(id: $0.id) }
    }

    /// Longer names come first, so "uber eats" wins over "uber".
    private static let shops: [(word: String, id: String)] = [
        ("groceries", "carrefour,lidl,aldi,monoprix,franprix,auchan,intermarche,leclerc,casino,picard,super u,hyper u,naturalia,biocoop,monop,g20,cora,grand frais,aziza,magasin general"),
        ("food", "uber eats,deliveroo,just eat,mcdonald s,mcdonalds,mcdo,burger king,kfc,starbucks,paul,subway,five guys,domino s,restaurant,cafe,boulangerie,brasserie,pizzeria,too good to go"),
        ("transport", "uber,bolt,taxi,g7,ratp,navigo,idf mobilites,ile de france mobilites,lime,dott,velib,blablacar,totalenergies,shell,esso,indigo parking,parking"),
        ("travel", "sncf,sncf connect,ouigo,eurostar,trainline,flixbus,air france,transavia,easyjet,ryanair,tunisair,nouvelair,booking,booking com,airbnb,hotel"),
        ("subs", "netflix,spotify,deezer,disney plus,canal plus,youtube premium,google one,google youtube,icloud,apple com bill,amazon prime,openai,claude ai,anthropic"),
        ("shopping", "amazon,zara,h m,uniqlo,primark,decathlon,ikea,fnac,darty,apple store,zalando,vinted,shein,temu,aliexpress,cdiscount,leroy merlin,action,sephora,celio"),
        ("health", "pharmacie,doctolib,dentiste,laboratoire,opticien,mutuelle"),
        ("bills", "edf,engie,free mobile,free,orange,sfr,bouygues telecom,sosh,red by sfr,veolia,ooredoo"),
        ("leisure", "ugc,pathe,mk2,cinema,steam,playstation,nintendo,basic fit,fitness park,musee,theatre"),
        ("insurance", "maif,macif,matmut,axa,allianz,luko,direct assurance"),
        ("taxes", "dgfip,impots"),
    ].flatMap { id, words in words.split(separator: ",").map { (String($0), id) } }
        .sorted { $0.0.count > $1.0.count }
}
