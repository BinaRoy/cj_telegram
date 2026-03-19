package ohos_app_cangjie_entry.utils

import std.collection.ArrayList
import std.convert.*

/**
 * 解析后的电话号码结构
 */
public class ParsedPhoneNumber {
    public var countryCode: String = ""
    public var nationalNumber: String = ""
    public var type_: String = "unknown"

    public init() {}

    public init(countryCode!: String, nationalNumber!: String, type_!: String = "unknown") {
        this.countryCode = countryCode
        this.nationalNumber = nationalNumber
        this.type_ = type_
    }
}

/**
 * 电话号码格式化工具（纯工具库，非 Service）
 *
 * 提供：
 * - formatPhoneNumber: 格式化完整号码，如 "+1 (555) 123-4567"
 * - interactiveFormat: 输入时实时格式化
 * - normalizePhoneNumber: 去除非数字字符（保留前导 +）
 * - isValidPhoneNumber: 基本长度与数字校验
 * - parsePhoneNumber: 解析任意格式为结构化数据
 * - getExampleNumber: 获取国家示例号码
 * - getNumberType: 获取号码类型（mobile/fixed_line/unknown）
 * - isValidForRegion: 校验号码是否对指定地区有效
 *
 * 与 CountryData.cj 配合使用，扩展国家格式化规则
 */
public func formatPhoneNumber(countryCode: String, nationalNumber: String): String {
    let digits = extractDigits(nationalNumber)
    if (digits.size == 0) { return "+" + normalizeCountryCode(countryCode) }
    let (pattern, _min, _max) = getFormatPattern(normalizeCountryCode(countryCode))
    let formatted = applyPattern(digits, pattern)
    return "+" + normalizeCountryCode(countryCode) + " " + formatted
}

/**
 * 输入时实时格式化，在正确位置插入空格
 */
public func interactiveFormat(countryCode: String, rawInput: String): String {
    let digits = extractDigits(rawInput)
    if (digits.size == 0) { return "" }
    let (pattern, _min, _max) = getFormatPattern(normalizeCountryCode(countryCode))
    return applyPattern(digits, pattern)
}

/**
 * 去除所有非数字字符，保留前导 +
 */
public func normalizePhoneNumber(input: String): String {
    var result = ""
    var seenPlus = false
    let runes = input.toRuneArray()
    for (i in 0..runes.size) {
        let r = runes[i]
        let code = UInt32(r)
        if (code == 43) {
            if (!seenPlus && result.size == 0) {
                result = result + "+"
                seenPlus = true
            }
        } else if (code >= 48 && code <= 57) {
            result = result + r.toString()
        }
    }
    return result
}

/**
 * 基本校验：长度符合国家规则，且仅含数字
 */
public func isValidPhoneNumber(countryCode: String, nationalNumber: String): Bool {
    let digits = extractDigits(nationalNumber)
    if (digits.size == 0) { return false }
    let (_, minLen, maxLen) = getFormatPattern(normalizeCountryCode(countryCode))
    return Int32(digits.size) >= minLen && Int32(digits.size) <= maxLen
}

/**
 * 解析任意格式输入为结构化数据（国家码、国内号码、类型）
 * 支持 "+15551234567"、"86 138 1234 5678" 等格式
 */
public func parsePhoneNumber(input: String): ParsedPhoneNumber {
    let normalized = normalizePhoneNumber(input)
    if (normalized.size == 0) {
        return ParsedPhoneNumber()
    }
    let digitsOnly = extractDigits(normalized)
    if (digitsOnly.size == 0) {
        return ParsedPhoneNumber()
    }
    let (cc, national) = extractCountryCodeAndNational(digitsOnly)
    let numType = getNumberType(cc, national)
    return ParsedPhoneNumber(countryCode: cc, nationalNumber: national, type_: numType)
}

/**
 * 获取指定国家的示例国内号码（用于占位/提示）
 */
public func getExampleNumber(countryCode: String): String {
    let dialCode = normalizeCountryCode(countryCode)
    let (_, minLen, _) = getFormatPattern(dialCode)
    return getExampleForDialCode(dialCode, minLen)
}

/**
 * 获取号码类型：mobile、fixed_line、unknown
 */
public func getNumberType(countryCode: String, nationalNumber: String): String {
    let digits = extractDigits(nationalNumber)
    if (digits.size == 0) { return "unknown" }
    let dialCode = normalizeCountryCode(countryCode)
    match (dialCode) {
        case "86" => if (digits.size >= 3 && (digits.startsWith("13") || digits.startsWith("15") || digits.startsWith("18") || digits.startsWith("19"))) { "mobile" } else { "unknown" }
        case "1" => if (digits.size >= 3 && digits.startsWith("555")) { "fixed_line" } else { "unknown" }
        case "44" => if (digits.size >= 4 && (digits.startsWith("7") || digits.startsWith("74") || digits.startsWith("75") || digits.startsWith("76") || digits.startsWith("77") || digits.startsWith("78") || digits.startsWith("79"))) { "mobile" } else { "unknown" }
        case "49" => if (digits.size >= 4 && (digits.startsWith("15") || digits.startsWith("16") || digits.startsWith("17"))) { "mobile" } else { "unknown" }
        case "81" => if (digits.size >= 2 && (digits.startsWith("90") || digits.startsWith("80") || digits.startsWith("70") || digits.startsWith("60") || digits.startsWith("50"))) { "mobile" } else { "unknown" }
        case _ => "unknown"
    }
}

/**
 * 校验号码对指定地区是否有效
 * regionCode 如 "US"、"CN"、"GB"，映射到国家拨号码
 */
public func isValidForRegion(phoneNumber: String, regionCode: String): Bool {
    let dialCode = regionToDialCode(regionCode)
    let normalized = normalizePhoneNumber(phoneNumber)
    if (normalized.size == 0) { return false }
    let digitsOnly = extractDigits(normalized)
    if (!normalized.startsWith("+")) {
        return isValidPhoneNumber(dialCode, digitsOnly)
    }
    let (cc, national) = extractCountryCodeAndNational(digitsOnly)
    if (cc != dialCode) { return false }
    return isValidPhoneNumber(cc, national)
}

// --- 私有辅助 ---

private func regionToDialCode(region: String): String {
    let r = region.toAsciiLower()
    match (r) {
        case "us" | "ca" => "1"
        case "gb" | "uk" => "44"
        case "cn" | "china" => "86"
        case "jp" | "japan" => "81"
        case "kr" | "korea" => "82"
        case "de" | "germany" => "49"
        case "fr" | "france" => "33"
        case "in" | "india" => "91"
        case "ru" | "russia" => "7"
        case "br" | "brazil" => "55"
        case "au" | "australia" => "61"
        case "mx" | "mexico" => "52"
        case "it" | "italy" => "39"
        case "es" | "spain" => "34"
        case "nl" | "netherlands" => "31"
        case "pl" | "poland" => "48"
        case "tr" | "turkey" => "90"
        case "vn" | "vietnam" => "84"
        case "hk" | "hong kong" => "852"
        case "tw" | "taiwan" => "886"
        case _ => region
    }
}

private func extractCountryCodeAndNational(digitsOnly: String): (String, String) {
    let knownCodes = ["1", "7", "20", "27", "30", "31", "32", "33", "34", "36", "39", "40", "41", "43", "44", "45", "46", "47", "48", "49", "51", "52", "53", "54", "55", "56", "57", "58", "60", "61", "62", "63", "64", "65", "66", "81", "82", "84", "86", "90", "91", "92", "93", "94", "98", "212", "213", "234", "254", "351", "352", "353", "358", "375", "380", "420", "852", "853", "880", "886", "964", "965", "966", "971", "972", "974", "998"]
    var bestCc = ""
    var bestLen: Int64 = 0
    for (cc in knownCodes) {
        if (digitsOnly.startsWith(cc) && Int64(cc.size) > bestLen) {
            let rest = digitsOnly[cc.size..digitsOnly.size]
            if (rest.size >= 6 && rest.size <= 15) {
                bestCc = cc
                bestLen = Int64(cc.size)
            }
        }
    }
    if (bestCc.size > 0) {
        return (bestCc, digitsOnly[bestCc.size..digitsOnly.size])
    }
    return ("", digitsOnly)
}

private func getExampleForDialCode(dialCode: String, minLen: Int32): String {
    match (dialCode) {
        case "1" => "5551234567"
        case "86" => "13812345678"
        case "44" => "7911123456"
        case "81" => "9012345678"
        case "49" => "15123456789"
        case "33" => "612345678"
        case "39" => "3123456789"
        case "34" => "612345678"
        case "91" => "9876543210"
        case "7" => "9123456789"
        case "55" => "11987654321"
        case "61" => "412345678"
        case "82" => "1012345678"
        case "52" => "5512345678"
        case "84" => "912345678"
        case "90" => "5321234567"
        case "852" => "91234567"
        case "886" => "912345678"
        case _ =>
            var ex = ""
            for (i in 0..Int64(minLen)) {
                ex = ex + (if (i == 0) { "5" } else { "0" })
            }
            if (ex.size == 0) { ex = "5551234" }
            ex
    }
}

private func normalizeCountryCode(code: String): String {
    if (code.startsWith("+")) {
        return code[1..code.size]
    }
    return code
}

private func extractDigits(s: String): String {
    var out = ""
    let runes = s.toRuneArray()
    for (r in runes) {
        let code = UInt32(r)
        if (code >= 48 && code <= 57) {
            out = out + r.toString()
        }
    }
    return out
}

/**
 * 返回 (pattern, minLen, maxLen)
 * pattern 为空格分隔的组大小，如 "3 3 4"
 */
private func getFormatPattern(dialCode: String): (String, Int32, Int32) {
    match (dialCode) {
        case "1" => ("3 3 4", 10, 10)           // US/Canada
        case "7" => ("3 3 2 2", 10, 10)         // Russia/Kazakhstan
        case "20" => ("3 3 4", 9, 9)             // Egypt
        case "27" => ("2 3 4", 9, 9)             // South Africa
        case "30" => ("3 3 4", 10, 10)           // Greece
        case "31" => ("2 3 4", 9, 9)             // Netherlands
        case "32" => ("3 2 2 2", 9, 9)           // Belgium
        case "33" => ("1 2 2 2 2", 9, 9)        // France
        case "34" => ("3 3 3", 9, 9)             // Spain
        case "36" => ("2 3 4", 9, 9)             // Hungary
        case "39" => ("3 3 4", 9, 10)            // Italy
        case "40" => ("3 3 4", 9, 9)             // Romania
        case "41" => ("2 3 4 4", 9, 9)          // Switzerland
        case "43" => ("3 4 4", 9, 10)            // Austria
        case "44" => ("4 3 4", 10, 10)           // UK
        case "45" => ("2 2 2 2", 8, 8)          // Denmark
        case "46" => ("2 3 4", 9, 9)            // Sweden
        case "47" => ("3 2 2", 8, 8)             // Norway
        case "48" => ("3 3 3", 9, 9)             // Poland
        case "49" => ("3 3 4 4", 10, 11)        // Germany
        case "51" => ("3 3 3", 9, 9)             // Peru
        case "52" => ("3 3 4", 10, 10)           // Mexico
        case "53" => ("3 4", 8, 8)               // Cuba
        case "54" => ("2 4 4", 10, 10)          // Argentina
        case "55" => ("2 5 4", 10, 11)           // Brazil
        case "56" => ("1 4 4", 9, 9)             // Chile
        case "57" => ("3 3 4", 10, 10)           // Colombia
        case "58" => ("3 3 4", 10, 10)           // Venezuela
        case "60" => ("2 3 4", 9, 10)            // Malaysia
        case "61" => ("1 4 4", 9, 9)             // Australia
        case "62" => ("3 4 4", 10, 11)          // Indonesia
        case "63" => ("3 3 4", 10, 10)           // Philippines
        case "64" => ("2 3 4", 9, 9)             // New Zealand
        case "65" => ("4 4", 8, 8)               // Singapore
        case "66" => ("3 3 4", 9, 9)             // Thailand
        case "81" => ("3 4 4", 10, 10)          // Japan
        case "82" => ("3 4 4", 9, 10)            // South Korea
        case "84" => ("3 3 4", 9, 10)            // Vietnam
        case "86" => ("3 4 4", 11, 11)           // China
        case "90" => ("3 3 4", 10, 10)           // Turkey
        case "91" => ("5 5", 10, 10)             // India
        case "92" => ("3 3 4", 10, 10)           // Pakistan
        case "93" => ("2 3 4", 9, 9)             // Afghanistan
        case "94" => ("2 3 4", 9, 9)            // Sri Lanka
        case "98" => ("3 3 4", 10, 10)          // Iran
        case "212" => ("2 2 2 2", 9, 9)         // Morocco
        case "213" => ("2 2 2 2", 9, 9)        // Algeria
        case "234" => ("3 3 4", 10, 10)         // Nigeria
        case "254" => ("3 3 3", 9, 9)           // Kenya
        case "351" => ("3 3 3", 9, 9)           // Portugal
        case "352" => ("3 3 3", 9, 9)           // Luxembourg
        case "353" => ("2 3 4", 9, 9)           // Ireland
        case "358" => ("2 3 4", 9, 10)          // Finland
        case "380" => ("2 3 2 2", 9, 9)         // Ukraine
        case "420" => ("3 3 3", 9, 9)           // Czech Republic
        case "852" => ("4 4", 8, 8)             // Hong Kong
        case "853" => ("4 4", 8, 8)             // Macau
        case "886" => ("3 4 4", 9, 9)          // Taiwan
        case "964" => ("3 3 4", 10, 10)         // Iraq
        case "965" => ("4 4", 8, 8)             // Kuwait
        case "966" => ("3 3 4", 9, 9)           // Saudi Arabia
        case "971" => ("2 3 4", 9, 9)           // UAE
        case "974" => ("4 4", 8, 8)             // Qatar
        case "880" => ("4 4", 10, 10)           // Bangladesh
        case "375" => ("2 3 2 2", 9, 9)        // Belarus
        case "998" => ("2 3 4", 9, 9)           // Uzbekistan
        case "972" => ("2 3 4", 9, 9)           // Israel
        case _ => ("3 3 4", 6, 15)              // 默认
    }
}

/**
 * 按 pattern 将 digits 分组插入空格
 * pattern 如 "3 3 4" 表示 3+3+4 位
 */
private func applyPattern(digits: String, pattern: String): String {
    let groups = splitPattern(pattern)
    var out = ""
    var idx: Int64 = 0
    let runes = digits.toRuneArray()
    for (g in groups) {
        if (idx >= Int64(runes.size)) { break }
        if (out.size > 0) { out = out + " " }
        let count = if (idx + g <= Int64(runes.size)) { g } else { Int64(runes.size) - idx }
        for (j in 0..count) {
            out = out + runes[idx + j].toString()
        }
        idx = idx + g
    }
    if (idx < Int64(runes.size)) {
        if (out.size > 0) { out = out + " " }
        for (j in idx..Int64(runes.size)) {
            out = out + runes[j].toString()
        }
    }
    return out
}

private func splitPattern(pattern: String): ArrayList<Int64> {
    let parts = ArrayList<Int64>()
    var cur = ""
    let runes = pattern.toRuneArray()
    for (i in 0..runes.size) {
        let r = runes[i]
        let code = UInt32(r)
        if (code >= 48 && code <= 57) {
            cur = cur + r.toString()
        } else if (cur.size > 0) {
            parts.add(Int64.parse(cur))
            cur = ""
        }
    }
    if (cur.size > 0) {
        parts.add(Int64.parse(cur))
    }
    return parts
}
