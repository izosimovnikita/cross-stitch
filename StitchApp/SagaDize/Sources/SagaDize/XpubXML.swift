import Foundation

/// Лёгкое дерево-представление xpub: xpub-файлы — «склейка» фрагментов без общего корня,
/// поэтому оборачиваем весь текст в виртуальный корень и парим NSXMLParser'ом.
/// Порт подхода эталона (ET.fromstring('<__saga_root>'+body+'</__saga_root>')).
final class XNode {
    let name: String
    var attrs: [String: String] = [:]
    var children: [XNode] = []

    init(name: String) { self.name = name }

    func find(_ tag: String) -> XNode? { children.first(where: { $0.name == tag }) }

    func all(_ tag: String) -> [XNode] { children.filter { $0.name == tag } }

    func all(_ tag: String, attrs: [(String, String)]) -> [XNode] {
        children.filter { n in
            n.name == tag && attrs.allSatisfy { n.attrs[$0.0] == $0.1 }
        }
    }

    /// Рекурсивный обход: все потомки с данным именем (аналог .iter() в Python-эталоне).
    func descendants(_ tag: String) -> [XNode] {
        var out = all(tag)
        for c in children { out += c.descendants(tag) }
        return out
    }
}

enum XpubXML {
    /// Парсит xpub-текст (возможно, со склеенными объявлениями <?xml?> в середине).
    static func parse(_ text: String) throws -> XNode {
        var body = text
        // Убираем первое объявление (оно не может быть в середине),
        // а вставленные посреди — удаляем: NSXMLParser их не переживёт.
        while let r = body.range(of: "<?xml") {
            // удаляем до закрывающего '?>' или всю строку-хвост
            if let end = body[r.lowerBound...].range(of: "?>") {
                body.removeSubrange(r.lowerBound..<end.upperBound)
            } else {
                body.removeSubrange(r.lowerBound..<body.endIndex)
                break
            }
        }
        let wrapped = "<__saga_root>" + body + "</__saga_root>"
        guard let data = wrapped.data(using: .utf8) else {
            throw SagaDizeError.xmlFailed("не удалось декодировать xpub в utf-8")
        }
        let parser = NSXMLParser(data: data)
        let ctx = Context()
        parser.delegate = ctx
        parser.shouldProcessNamespaces = false
        guard parser.parse() else {
            let err = parser.parserError?.localizedDescription ?? "неизвестная ошибка"
            throw SagaDizeError.xmlFailed(err)
        }
        return ctx.root
    }

    private final class Context: NSObject, XMLParserDelegate {
        let root: XNode
        private var stack: [XNode]

        override init() {
            let r = XNode(name: "__saga_root")
            root = r
            stack = [r]
        }

        func parser(_ parser: XMLParser,
                    didStartElement elementName: String,
                    namespaceURI: String?,
                    qualifiedName: String?,
                    attributes: [String: String] = [:]) {
            // Имена элементов в .xpub приходят вперемешку (Properties/properties, Blocks/blocks,
            // Hoops/hoops) — приводим к нижнему регистру, как в Python-эталоне.
            let node = XNode(name: elementName.lowercased())
            for (k, v) in attributes { node.attrs[k.lowercased()] = v }
            stack.last?.children.append(node)
            // Пустые элементы (<block .../>) самозакрываются — NSXMLParser зовёт
            // didEndElement сразу, стек при этом корректен.
            stack.append(node)
        }

        func parser(_ parser: XMLParser, didEndElement elementName: String,
                    namespaceURI: String?, qualifiedName qName: String?) {
            if stack.count > 1 { stack.removeLast() }
        }

        func parser(_ parser: XMLParser, parseErrorOccurred parseError: Error) {}
    }
}
