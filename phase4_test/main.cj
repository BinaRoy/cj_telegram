package phase4_test

import std.collection.*

/**
 * Phase 4.1 网络服务编译测试
 * 
 * 此文件用于验证 Phase 4.1 代码能否通过 cjc 编译
 */

main(): Int64 {
    println("=== Phase 4.1 网络服务编译测试 ===")
    println("")
    
    var passed = 0
    var failed = 0
    
    // ========== 测试 1: HttpResult ==========
    println("[Test 1] HttpResult 测试...")
    
    let okResult = HttpResult.ok("test body", statusCode: 200)
    if (okResult.success && okResult.statusCode == 200 && okResult.body == "test body") {
        println("  ✓ HttpResult.ok() 正常")
        passed += 1
    } else {
        println("  ✗ HttpResult.ok() 失败")
        failed += 1
    }
    
    let errorResult = HttpResult.error("error message", statusCode: 404)
    if (!errorResult.success && errorResult.statusCode == 404 && errorResult.errorMessage == "error message") {
        println("  ✓ HttpResult.error() 正常")
        passed += 1
    } else {
        println("  ✗ HttpResult.error() 失败")
        failed += 1
    }
    
    if (okResult.isHttpSuccess() && !errorResult.isHttpSuccess()) {
        println("  ✓ isHttpSuccess() 正常")
        passed += 1
    } else {
        println("  ✗ isHttpSuccess() 失败")
        failed += 1
    }
    
    // ========== 测试 2: HttpMethod ==========
    println("")
    println("[Test 2] HttpMethod 测试...")
    
    let getMethod = HttpMethod.GET
    let postMethod = HttpMethod.POST
    if (getMethod.toString() == "GET" && postMethod.toString() == "POST") {
        println("  ✓ HttpMethod.toString() 正常")
        passed += 1
    } else {
        println("  ✗ HttpMethod.toString() 失败")
        failed += 1
    }
    
    // ========== 测试 3: HttpRequest ==========
    println("")
    println("[Test 3] HttpRequest 测试...")
    
    let request = HttpRequest()
    request.url = "https://api.example.com/test"
    request.method = HttpMethod.POST
    request.body = "{\"key\": \"value\"}"
    let _ = request.setJsonContentType()
    
    let isPost = match (request.method) {
        case POST => true
        case _ => false
    }
    if (request.url == "https://api.example.com/test" && isPost) {
        println("  ✓ HttpRequest 基本属性正常")
        passed += 1
    } else {
        println("  ✗ HttpRequest 基本属性失败")
        failed += 1
    }
    
    // ========== 测试 4: JsonParser - 简单对象 ==========
    println("")
    println("[Test 4] JsonParser 简单对象测试...")
    
    let json1 = "{\"name\": \"Alice\", \"age\": 25, \"active\": true}"
    let obj1 = JsonParser.parseObject(json1)
    
    if (obj1.getString("name") == "Alice") {
        println("  ✓ getString() 正常: " + obj1.getString("name"))
        passed += 1
    } else {
        println("  ✗ getString() 失败")
        failed += 1
    }
    
    if (obj1.getInt("age") == 25) {
        let ageVal = obj1.getInt("age")
        println("  ✓ getInt() 正常: ${ageVal}")
        passed += 1
    } else {
        println("  ✗ getInt() 失败")
        failed += 1
    }
    
    if (obj1.getBool("active") == true) {
        println("  ✓ getBool() 正常")
        passed += 1
    } else {
        println("  ✗ getBool() 失败")
        failed += 1
    }
    
    // ========== 测试 5: JsonParser - 嵌套对象 ==========
    println("")
    println("[Test 5] JsonParser 嵌套对象测试...")
    
    let json2 = "{\"user\": {\"id\": 123, \"name\": \"Bob\"}}"
    let obj2 = JsonParser.parseObject(json2)
    let userObj = obj2.getObject("user")
    
    if (userObj.getInt("id") == 123 && userObj.getString("name") == "Bob") {
        println("  ✓ 嵌套对象解析正常")
        passed += 1
    } else {
        println("  ✗ 嵌套对象解析失败")
        failed += 1
    }
    
    // ========== 测试 6: JsonParser - 数组 ==========
    println("")
    println("[Test 6] JsonParser 数组测试...")
    
    let json3 = "[{\"id\": 1, \"name\": \"A\"}, {\"id\": 2, \"name\": \"B\"}]"
    let arr = JsonParser.parseArray(json3)
    
    if (arr.size() == 2) {
        println("  ✓ 数组长度正常: ${arr.size()}")
        passed += 1
    } else {
        println("  ✗ 数组长度失败: ${arr.size()}")
        failed += 1
    }
    
    let firstObj = arr.getObject(0)
    if (firstObj.getInt("id") == 1 && firstObj.getString("name") == "A") {
        println("  ✓ 数组元素解析正常")
        passed += 1
    } else {
        println("  ✗ 数组元素解析失败")
        failed += 1
    }
    
    // ========== 测试 7: JsonObject 序列化 ==========
    println("")
    println("[Test 7] JsonObject 序列化测试...")
    
    let newObj = JsonObject()
    newObj.setString("message", "Hello")
    newObj.setInt("count", 42)
    newObj.setBool("success", true)
    
    let jsonStr = newObj.toJsonString()
    if (jsonStr.contains("message") && jsonStr.contains("Hello") && jsonStr.contains("42")) {
        println("  ✓ 序列化正常: " + jsonStr)
        passed += 1
    } else {
        println("  ✗ 序列化失败")
        failed += 1
    }
    
    // ========== 测试 8: HttpClient Mock 模式 ==========
    println("")
    println("[Test 8] HttpClient Mock 模式测试...")
    
    let client = HttpClient.getInstance()
    let _ = client.setBaseUrl("https://api.telegram.org")
    let _ = client.setMockMode(true)
    
    let mockResult = client.get("/chats")
    if (mockResult.success && mockResult.body.contains("ok")) {
        println("  ✓ Mock GET 请求正常")
        passed += 1
    } else {
        println("  ✗ Mock GET 请求失败")
        failed += 1
    }
    
    let postResult = client.post("/sendMessage", "{\"chat_id\": 1, \"text\": \"test\"}")
    if (postResult.success && postResult.body.contains("message_id")) {
        println("  ✓ Mock POST 请求正常")
        passed += 1
    } else {
        println("  ✗ Mock POST 请求失败")
        failed += 1
    }
    
    // ========== 测试 9: ApiClient ==========
    println("")
    println("[Test 9] ApiClient 测试...")
    
    let api = ApiClient.getInstance()
    let _ = api.setBotToken("test_token")
    let _ = api.setMockMode(true)
    
    let chatsResult = api.getChats()
    if (chatsResult.ok) {
        println("  ✓ getChats() 返回 ok")
        passed += 1
    } else {
        println("  ✗ getChats() 失败")
        failed += 1
    }
    
    if (chatsResult.hasResult()) {
        let chats = chatsResult.getResult()
        println("  ✓ 获取聊天列表正常，数量: ${chats.size}")
        passed += 1
    } else {
        println("  ✗ 聊天列表为空")
        failed += 1
    }
    
    // ========== 测试 10: ApiResult ==========
    println("")
    println("[Test 10] ApiResult 泛型测试...")
    
    let apiResult = ApiResult<String>()
    apiResult.ok = true
    apiResult.result = Some("test value")
    
    if (apiResult.hasResult() && apiResult.getResult() == "test value") {
        println("  ✓ ApiResult 泛型正常")
        passed += 1
    } else {
        println("  ✗ ApiResult 泛型失败")
        failed += 1
    }
    
    // ========== 测试 11: HashMap 集合 ==========
    println("")
    println("[Test 11] HashMap 集合测试...")
    
    var map = HashMap<String, Int64>()
    map["a"] = 1
    map["b"] = 2
    map["c"] = 3
    
    if (map.size == 3 && map.contains("a") && map.get("b").getOrThrow() == 2) {
        println("  ✓ HashMap 操作正常")
        passed += 1
    } else {
        println("  ✗ HashMap 操作失败")
        failed += 1
    }
    
    // ========== 测试 12: ArrayList 集合 ==========
    println("")
    println("[Test 12] ArrayList 集合测试...")
    
    var list = ArrayList<String>()
    list.add("first")
    list.add("second")
    list.add("third")
    
    if (list.size == 3 && list.get(0) == "first" && list.get(2) == "third") {
        println("  ✓ ArrayList 操作正常")
        passed += 1
    } else {
        println("  ✗ ArrayList 操作失败")
        failed += 1
    }
    
    // ========== 测试结果汇总 ==========
    println("")
    println("===================================")
    println("测试结果汇总")
    println("===================================")
    println("✅ 通过: ${passed}")
    println("❌ 失败: ${failed}")
    println("===================================")
    
    if (failed == 0) {
        println("")
        println("🎉 所有测试通过！Phase 4.1 代码编译验证成功！")
        return 0
    } else {
        println("")
        println("[WARN] 有 ${failed} 个测试失败")
        return 1
    }
}
