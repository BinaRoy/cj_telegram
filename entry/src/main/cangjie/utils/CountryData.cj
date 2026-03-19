package ohos_app_cangjie_entry.utils

import std.collection.ArrayList

/**
 * 国家代码数据工具
 * 
 * 提供 ISO 3166 常用国家列表、搜索、验证
 * 每项为 [国家名, 拨号代码, 国旗 emoji]
 */
public func getCountryList(): ArrayList<Array<String>> {
    let list = ArrayList<Array<String>>()
    list.add(["Afghanistan", "+93", "🇦🇫"])
    list.add(["Argentina", "+54", "🇦🇷"])
    list.add(["Australia", "+61", "🇦🇺"])
    list.add(["Austria", "+43", "🇦🇹"])
    list.add(["Bangladesh", "+880", "🇧🇩"])
    list.add(["Belarus", "+375", "🇧🇾"])
    list.add(["Belgium", "+32", "🇧🇪"])
    list.add(["Brazil", "+55", "🇧🇷"])
    list.add(["Canada", "+1", "🇨🇦"])
    list.add(["Chile", "+56", "🇨🇱"])
    list.add(["China", "+86", "🇨🇳"])
    list.add(["Colombia", "+57", "🇨🇴"])
    list.add(["Czech Republic", "+420", "🇨🇿"])
    list.add(["Denmark", "+45", "🇩🇰"])
    list.add(["Egypt", "+20", "🇪🇬"])
    list.add(["Finland", "+358", "🇫🇮"])
    list.add(["France", "+33", "🇫🇷"])
    list.add(["Germany", "+49", "🇩🇪"])
    list.add(["Greece", "+30", "🇬🇷"])
    list.add(["Hong Kong", "+852", "🇭🇰"])
    list.add(["Hungary", "+36", "🇭🇺"])
    list.add(["India", "+91", "🇮🇳"])
    list.add(["Indonesia", "+62", "🇮🇩"])
    list.add(["Iran", "+98", "🇮🇷"])
    list.add(["Iraq", "+964", "🇮🇶"])
    list.add(["Ireland", "+353", "🇮🇪"])
    list.add(["Israel", "+972", "🇮🇱"])
    list.add(["Italy", "+39", "🇮🇹"])
    list.add(["Japan", "+81", "🇯🇵"])
    list.add(["Kazakhstan", "+7", "🇰🇿"])
    list.add(["Kenya", "+254", "🇰🇪"])
    list.add(["South Korea", "+82", "🇰🇷"])
    list.add(["Kuwait", "+965", "🇰🇼"])
    list.add(["Malaysia", "+60", "🇲🇾"])
    list.add(["Mexico", "+52", "🇲🇽"])
    list.add(["Morocco", "+212", "🇲🇦"])
    list.add(["Netherlands", "+31", "🇳🇱"])
    list.add(["New Zealand", "+64", "🇳🇿"])
    list.add(["Nigeria", "+234", "🇳🇬"])
    list.add(["Norway", "+47", "🇳🇴"])
    list.add(["Pakistan", "+92", "🇵🇰"])
    list.add(["Peru", "+51", "🇵🇪"])
    list.add(["Philippines", "+63", "🇵🇭"])
    list.add(["Poland", "+48", "🇵🇱"])
    list.add(["Portugal", "+351", "🇵🇹"])
    list.add(["Qatar", "+974", "🇶🇦"])
    list.add(["Romania", "+40", "🇷🇴"])
    list.add(["Russia", "+7", "🇷🇺"])
    list.add(["Saudi Arabia", "+966", "🇸🇦"])
    list.add(["Singapore", "+65", "🇸🇬"])
    list.add(["South Africa", "+27", "🇿🇦"])
    list.add(["Spain", "+34", "🇪🇸"])
    list.add(["Sweden", "+46", "🇸🇪"])
    list.add(["Switzerland", "+41", "🇨🇭"])
    list.add(["Taiwan", "+886", "🇹🇼"])
    list.add(["Thailand", "+66", "🇹🇭"])
    list.add(["Turkey", "+90", "🇹🇷"])
    list.add(["Ukraine", "+380", "🇺🇦"])
    list.add(["United Arab Emirates", "+971", "🇦🇪"])
    list.add(["United Kingdom", "+44", "🇬🇧"])
    list.add(["United States", "+1", "🇺🇸"])
    list.add(["Uzbekistan", "+998", "🇺🇿"])
    list.add(["Venezuela", "+58", "🇻🇪"])
    list.add(["Vietnam", "+84", "🇻🇳"])
    return list
}

/**
 * 按名称或拨号代码搜索国家
 * 返回匹配的索引数组
 */
public func searchCountries(query: String): Array<Int64> {
    let countries = getCountryList()
    let result = ArrayList<Int64>()
    let q = query.toAsciiLower()
    for (i in 0..Int64(countries.size)) {
        if (q.size == 0) {
            result.add(i)
        } else {
            let name = countries[i][0].toAsciiLower()
            let code = countries[i][1]
            if (name.contains(q) || code.contains(q)) {
                result.add(i)
            }
        }
    }
    return Array<Int64>(result.size, { j: Int64 => result[j] })
}

/**
 * 验证拨号代码是否在已知国家列表中
 */
public func isValidCountryCode(dialCode: String): Bool {
    let countries = getCountryList()
    for (i in 0..countries.size) {
        if (countries[i][1] == dialCode) {
            return true
        }
    }
    return false
}

/**
 * 根据拨号代码查找国家名
 */
public func getCountryNameByCode(dialCode: String): String {
    let countries = getCountryList()
    for (i in 0..countries.size) {
        if (countries[i][1] == dialCode) {
            return countries[i][0]
        }
    }
    return ""
}

/**
 * 根据拨号代码查找国旗 emoji
 */
public func getEmojiByCode(dialCode: String): String {
    let countries = getCountryList()
    for (i in 0..countries.size) {
        if (countries[i][1] == dialCode) {
            return countries[i][2]
        }
    }
    return ""
}

/**
 * 国家分区（用于 A-Z 分组显示）
 */
public class CountrySection {
    public var letter: String = ""
    public var indices: ArrayList<Int64> = ArrayList<Int64>()

    public init() {}

    public init(letter: String, indices: ArrayList<Int64>) {
        this.letter = letter
        this.indices = indices
    }
}

/**
 * 国家列表显示项（分区头或国家行）
 */
public class CountryDisplayItem <: ToString {
    public var isSection: Bool = false
    public var sectionLetter: String = ""
    public var countryIndex: Int64 = -1

    public static func section(letter: String): CountryDisplayItem {
        let item = CountryDisplayItem()
        item.isSection = true
        item.sectionLetter = letter
        return item
    }

    public static func country(idx: Int64): CountryDisplayItem {
        let item = CountryDisplayItem()
        item.isSection = false
        item.countryIndex = idx
        return item
    }

    public func toString(): String {
        if (this.isSection) {
            return "section_${this.sectionLetter}"
        }
        return "country_${this.countryIndex}"
    }
}

/**
 * 将国家索引按首字母分组
 */
public func buildCountrySections(filteredIndices: Array<Int64>): ArrayList<CountrySection> {
    let countries = getCountryList()
    let sections = ArrayList<CountrySection>()
    var currentLetter: String = ""
    var currentIndices = ArrayList<Int64>()

    for (idx in filteredIndices) {
        let name = countries[idx][0]
        let letter = if (name.size > 0) {
            let runes = name.toRuneArray()
            let code = Int64(UInt32(runes[0]))
            if (code >= 65 && code <= 90) { name[0..1] }
            else if (code >= 97 && code <= 122) { name[0..1].toAsciiUpper() }
            else if (code >= 48 && code <= 57) { "#" }
            else { "#" }
        } else { "#" }

        if (letter != currentLetter) {
            if (currentIndices.size > 0) {
                sections.add(CountrySection(currentLetter, currentIndices))
            }
            currentLetter = letter
            currentIndices = ArrayList<Int64>()
        }
        currentIndices.add(idx)
    }
    if (currentIndices.size > 0) {
        sections.add(CountrySection(currentLetter, currentIndices))
    }
    return sections
}

/**
 * 扁平化分区为显示项列表
 */
public func flattenCountrySections(sections: ArrayList<CountrySection>): ArrayList<CountryDisplayItem> {
    let result = ArrayList<CountryDisplayItem>()
    for (sec in sections) {
        result.add(CountryDisplayItem.section(sec.letter))
        for (idx in sec.indices) {
            result.add(CountryDisplayItem.country(idx))
        }
    }
    return result
}
