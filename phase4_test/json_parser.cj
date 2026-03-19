package phase4_test

import std.collection.*
import std.convert.*

/**
 * JSON 解析工具类
 * 纯仓颉版本，用于编译验证
 */
public class JsonParser {
    
    /**
     * 解析 JSON 字符串为 JsonObject
     */
    public static func parseObject(json: String): JsonObject {
        let trimmed = json.trimAscii()
        if (!trimmed.startsWith("{")) {
            return JsonObject()
        }
        
        let obj = JsonObject()
        let content = trimmed[1..(trimmed.size - 1)]
        
        obj.parseContent(content)
        return obj
    }
    
    /**
     * 解析 JSON 数组字符串为 JsonArray
     */
    public static func parseArray(json: String): JsonArray {
        let trimmed = json.trimAscii()
        if (!trimmed.startsWith("[")) {
            return JsonArray()
        }
        
        let arr = JsonArray()
        let content = trimmed[1..(trimmed.size - 1)]
        
        arr.parseContent(content)
        return arr
    }
    
    /**
     * 将 JsonObject 转换为 JSON 字符串
     */
    public static func stringify(obj: JsonObject): String {
        return obj.toJsonString()
    }
}

/**
 * JSON 对象类
 */
public class JsonObject {
    // 存储键值对
    private var data: HashMap<String, JsonValue> = HashMap<String, JsonValue>()
    
    /**
     * 获取字符串值
     */
    public func getString(key: String): String {
        let value = this.data.get(key)
        if (value.isSome()) {
            return value.getOrThrow().asString()
        }
        return ""
    }
    
    /**
     * 获取整数值
     */
    public func getInt(key: String): Int64 {
        let value = this.data.get(key)
        if (value.isSome()) {
            return value.getOrThrow().asInt()
        }
        return 0
    }
    
    /**
     * 获取浮点值
     */
    public func getFloat(key: String): Float64 {
        let value = this.data.get(key)
        if (value.isSome()) {
            return value.getOrThrow().asFloat()
        }
        return 0.0
    }
    
    /**
     * 获取布尔值
     */
    public func getBool(key: String): Bool {
        let value = this.data.get(key)
        if (value.isSome()) {
            return value.getOrThrow().asBool()
        }
        return false
    }
    
    /**
     * 获取嵌套对象
     */
    public func getObject(key: String): JsonObject {
        let value = this.data.get(key)
        if (value.isSome()) {
            return value.getOrThrow().asObject()
        }
        return JsonObject()
    }
    
    /**
     * 获取数组
     */
    public func getArray(key: String): JsonArray {
        let value = this.data.get(key)
        if (value.isSome()) {
            return value.getOrThrow().asArray()
        }
        return JsonArray()
    }
    
    /**
     * 检查是否包含某个键
     */
    public func has(key: String): Bool {
        return this.data.contains(key)
    }
    
    /**
     * 设置字符串值
     */
    public func setString(key: String, value: String) {
        this.data[key] = JsonValue.fromString(value)
    }
    
    /**
     * 设置整数值
     */
    public func setInt(key: String, value: Int64) {
        this.data[key] = JsonValue.fromInt(value)
    }
    
    /**
     * 设置布尔值
     */
    public func setBool(key: String, value: Bool) {
        this.data[key] = JsonValue.fromBool(value)
    }
    
    /**
     * 设置对象值
     */
    public func setObject(key: String, value: JsonObject) {
        this.data[key] = JsonValue.fromObject(value)
    }
    
    /**
     * 设置数组值
     */
    public func setArray(key: String, value: JsonArray) {
        this.data[key] = JsonValue.fromArray(value)
    }
    
    /**
     * 转换为 JSON 字符串
     */
    public func toJsonString(): String {
        var result = "{"
        var first = true
        
        for ((key, value) in this.data) {
            if (!first) {
                result += ","
            }
            result += "\"" + key + "\":" + value.toJsonString()
            first = false
        }
        
        result += "}"
        return result
    }
    
    /**
     * 解析 JSON 内容
     */
    public func parseContent(content: String) {
        var remaining = content.trimAscii()
        
        while (remaining.size > 0) {
            remaining = remaining.trimAscii()
            if (remaining.startsWith(",")) {
                remaining = remaining[1..].trimAscii()
            }
            
            if (remaining.size == 0) {
                break
            }
            
            // 解析键
            let keyResult = parseStringValue(remaining)
            let key = keyResult[0]
            remaining = keyResult[1].trimAscii()
            
            // 跳过冒号
            if (remaining.startsWith(":")) {
                remaining = remaining[1..].trimAscii()
            }
            
            // 解析值
            let valueResult = parseValue(remaining)
            this.data[key] = valueResult[0]
            remaining = valueResult[1]
        }
    }
}

/**
 * JSON 数组类
 */
public class JsonArray {
    private var items: ArrayList<JsonValue> = ArrayList<JsonValue>()
    
    /**
     * 获取数组长度
     */
    public func size(): Int64 {
        return this.items.size
    }
    
    /**
     * 获取指定索引的字符串值
     */
    public func getString(index: Int64): String {
        if (index >= 0 && index < this.items.size) {
            let optItem = this.items.get(index)
            if (optItem.isSome()) {
                return optItem.getOrThrow().asString()
            }
        }
        return ""
    }
    
    /**
     * 获取指定索引的整数值
     */
    public func getInt(index: Int64): Int64 {
        if (index >= 0 && index < this.items.size) {
            let optItem = this.items.get(index)
            if (optItem.isSome()) {
                return optItem.getOrThrow().asInt()
            }
        }
        return 0
    }
    
    /**
     * 获取指定索引的对象值
     */
    public func getObject(index: Int64): JsonObject {
        if (index >= 0 && index < this.items.size) {
            let optItem = this.items.get(index)
            if (optItem.isSome()) {
                return optItem.getOrThrow().asObject()
            }
        }
        return JsonObject()
    }
    
    /**
     * 获取所有对象
     */
    public func getObjects(): ArrayList<JsonObject> {
        var result = ArrayList<JsonObject>()
        for (item in this.items) {
            result.add(item.asObject())
        }
        return result
    }
    
    /**
     * 添加字符串元素
     */
    public func addString(value: String) {
        this.items.add(JsonValue.fromString(value))
    }
    
    /**
     * 添加整数元素
     */
    public func addInt(value: Int64) {
        this.items.add(JsonValue.fromInt(value))
    }
    
    /**
     * 添加对象元素
     */
    public func addObject(value: JsonObject) {
        this.items.add(JsonValue.fromObject(value))
    }
    
    /**
     * 转换为 JSON 字符串
     */
    public func toJsonString(): String {
        var result = "["
        var first = true
        
        for (item in this.items) {
            if (!first) {
                result += ","
            }
            result += item.toJsonString()
            first = false
        }
        
        result += "]"
        return result
    }
    
    /**
     * 解析 JSON 数组内容
     */
    public func parseContent(content: String) {
        var remaining = content.trimAscii()
        
        while (remaining.size > 0) {
            remaining = remaining.trimAscii()
            if (remaining.startsWith(",")) {
                remaining = remaining[1..].trimAscii()
            }
            
            if (remaining.size == 0) {
                break
            }
            
            let valueResult = parseValue(remaining)
            this.items.add(valueResult[0])
            remaining = valueResult[1]
        }
    }
}

/**
 * JSON 值类型枚举
 */
public enum JsonValueType {
    | STRING
    | INT
    | FLOAT
    | BOOL
    | OBJECT
    | ARRAY
    | NULL
}

/**
 * JSON 值类
 */
public class JsonValue {
    public var valueType: JsonValueType = JsonValueType.NULL
    
    private var stringValue: String = ""
    private var intValue: Int64 = 0
    private var floatValue: Float64 = 0.0
    private var boolValue: Bool = false
    private var objectValue: JsonObject = JsonObject()
    private var arrayValue: JsonArray = JsonArray()
    
    public static func fromString(value: String): JsonValue {
        let v = JsonValue()
        v.valueType = JsonValueType.STRING
        v.stringValue = value
        return v
    }
    
    public static func fromInt(value: Int64): JsonValue {
        let v = JsonValue()
        v.valueType = JsonValueType.INT
        v.intValue = value
        return v
    }
    
    public static func fromFloat(value: Float64): JsonValue {
        let v = JsonValue()
        v.valueType = JsonValueType.FLOAT
        v.floatValue = value
        return v
    }
    
    public static func fromBool(value: Bool): JsonValue {
        let v = JsonValue()
        v.valueType = JsonValueType.BOOL
        v.boolValue = value
        return v
    }
    
    public static func fromObject(value: JsonObject): JsonValue {
        let v = JsonValue()
        v.valueType = JsonValueType.OBJECT
        v.objectValue = value
        return v
    }
    
    public static func fromArray(value: JsonArray): JsonValue {
        let v = JsonValue()
        v.valueType = JsonValueType.ARRAY
        v.arrayValue = value
        return v
    }
    
    public static func fromNull(): JsonValue {
        let v = JsonValue()
        v.valueType = JsonValueType.NULL
        return v
    }
    
    public func asString(): String {
        match (this.valueType) {
            case STRING => this.stringValue
            case INT => this.intValue.toString()
            case FLOAT => this.floatValue.toString()
            case BOOL => if (this.boolValue) { "true" } else { "false" }
            case _ => ""
        }
    }
    
    public func asInt(): Int64 {
        match (this.valueType) {
            case INT => this.intValue
            case FLOAT => Int64(this.floatValue)
            case STRING => this.parseStringAsInt()
            case _ => 0
        }
    }
    
    private func parseStringAsInt(): Int64 {
        try {
            return Int64.parse(this.stringValue)
        } catch (_: Exception) {
            return 0
        }
    }
    
    public func asFloat(): Float64 {
        match (this.valueType) {
            case FLOAT => this.floatValue
            case INT => Float64(this.intValue)
            case STRING => this.parseStringAsFloat()
            case _ => 0.0
        }
    }
    
    private func parseStringAsFloat(): Float64 {
        try {
            return Float64.parse(this.stringValue)
        } catch (_: Exception) {
            return 0.0
        }
    }
    
    public func asBool(): Bool {
        match (this.valueType) {
            case BOOL => this.boolValue
            case STRING => this.stringValue == "true"
            case INT => this.intValue != 0
            case _ => false
        }
    }
    
    public func asObject(): JsonObject {
        match (this.valueType) {
            case OBJECT => this.objectValue
            case _ => JsonObject()
        }
    }
    
    public func asArray(): JsonArray {
        match (this.valueType) {
            case ARRAY => this.arrayValue
            case _ => JsonArray()
        }
    }
    
    public func isNull(): Bool {
        match (this.valueType) {
            case NULL => true
            case _ => false
        }
    }
    
    public func toJsonString(): String {
        match (this.valueType) {
            case STRING => "\"" + escapeJsonString(this.stringValue) + "\""
            case INT => this.intValue.toString()
            case FLOAT => this.floatValue.toString()
            case BOOL => if (this.boolValue) { "true" } else { "false" }
            case OBJECT => this.objectValue.toJsonString()
            case ARRAY => this.arrayValue.toJsonString()
            case NULL => "null"
        }
    }
}

// ========== 解析辅助函数 ==========

func parseStringValue(input: String): (String, String) {
    var s = input.trimAscii()
    
    if (!s.startsWith("\"")) {
        return ("", s)
    }
    
    var i: Int64 = 1
    var result = ""
    while (i < s.size) {
        let ch = s[i..(i + 1)]
        if (ch == "\\") {
            if (i + 1 < s.size) {
                let nextCh = s[(i + 1)..(i + 2)]
                match (nextCh) {
                    case "\"" => result += "\""
                    case "\\" => result += "\\"
                    case "n" => result += "\n"
                    case "r" => result += "\r"
                    case "t" => result += "\t"
                    case _ => result += nextCh
                }
                i += 2
            } else {
                i += 1
            }
        } else if (ch == "\"") {
            return (result, s[(i + 1)..])
        } else {
            result += ch
            i += 1
        }
    }
    
    return (result, "")
}

func parseValue(input: String): (JsonValue, String) {
    var s = input.trimAscii()
    
    if (s.size == 0) {
        return (JsonValue.fromNull(), "")
    }
    
    let firstChar = s[0..1]
    
    // 字符串
    if (firstChar == "\"") {
        let result = parseStringValue(s)
        return (JsonValue.fromString(result[0]), result[1])
    }
    
    // 对象
    if (firstChar == "{") {
        let endIdx = findMatchingBrace(s, "{", "}")
        let objStr = s[0..endIdx]
        let obj = JsonParser.parseObject(objStr)
        return (JsonValue.fromObject(obj), s[endIdx..])
    }
    
    // 数组
    if (firstChar == "[") {
        let endIdx = findMatchingBrace(s, "[", "]")
        let arrStr = s[0..endIdx]
        let arr = JsonParser.parseArray(arrStr)
        return (JsonValue.fromArray(arr), s[endIdx..])
    }
    
    // true
    if (s.startsWith("true")) {
        return (JsonValue.fromBool(true), s[4..])
    }
    
    // false
    if (s.startsWith("false")) {
        return (JsonValue.fromBool(false), s[5..])
    }
    
    // null
    if (s.startsWith("null")) {
        return (JsonValue.fromNull(), s[4..])
    }
    
    // 数字
    var numStr = ""
    var i: Int64 = 0
    var hasDecimal = false
    while (i < s.size) {
        let ch = s[i..(i + 1)]
        if (ch == "-" || ch == "+" || (ch >= "0" && ch <= "9")) {
            numStr += ch
            i += 1
        } else if (ch == "." && !hasDecimal) {
            numStr += ch
            hasDecimal = true
            i += 1
        } else {
            break
        }
    }
    
    if (numStr.size > 0) {
        if (hasDecimal) {
            try {
                let floatVal = Float64.parse(numStr)
                return (JsonValue.fromFloat(floatVal), s[i..])
            } catch (_: Exception) {
                // 解析失败，继续
            }
        } else {
            try {
                let intVal = Int64.parse(numStr)
                return (JsonValue.fromInt(intVal), s[i..])
            } catch (_: Exception) {
                // 解析失败，继续
            }
        }
    }
    
    return (JsonValue.fromNull(), s)
}

func findMatchingBrace(s: String, open: String, close: String): Int64 {
    var count = 0
    var inString = false
    var i: Int64 = 0
    
    while (i < s.size) {
        let ch = s[i..(i + 1)]
        
        if (ch == "\"" && (i == 0 || s[(i - 1)..i] != "\\")) {
            inString = !inString
        }
        
        if (!inString) {
            if (ch == open) {
                count += 1
            } else if (ch == close) {
                count -= 1
                if (count == 0) {
                    return i + 1
                }
            }
        }
        
        i += 1
    }
    
    return s.size
}

func escapeJsonString(s: String): String {
    var result = ""
    for (i in 0..s.size) {
        let ch = s[i..(i + 1)]
        match (ch) {
            case "\"" => result += "\\\""
            case "\\" => result += "\\\\"
            case "\n" => result += "\\n"
            case "\r" => result += "\\r"
            case "\t" => result += "\\t"
            case _ => result += ch
        }
    }
    return result
}
