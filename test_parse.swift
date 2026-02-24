import Foundation

// Test: parseJSON logic extracted from BrewServiceManager

struct TestService {
    let name: String
    let status: String
}

func parseBrewJSON(_ json: String) -> [TestService] {
    guard let data = json.data(using: .utf8) else { return [] }
    let trimmed = json.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty || trimmed == "[]" { return [] }
    guard let array = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
        return []
    }
    return array.compactMap { dict -> TestService? in
        guard let name = dict["name"] as? String else { return nil }
        let status = dict["status"] as? String ?? "unknown"
        return TestService(name: name, status: status)
    }
}

// Test cases
var passed = 0
var failed = 0

func assert(_ condition: Bool, _ message: String) {
    if condition {
        passed += 1
        print("  PASS: \(message)")
    } else {
        failed += 1
        print("  FAIL: \(message)")
    }
}

print("Running BrewPilot parse tests...")
print("")

// Test 1: Empty string
let empty = parseBrewJSON("")
assert(empty.isEmpty, "Empty string returns empty array")

// Test 2: Empty array
let emptyArray = parseBrewJSON("[]")
assert(emptyArray.isEmpty, "Empty JSON array returns empty array")

// Test 3: Single service
let single = parseBrewJSON("""
[{"name":"redis","status":"started","user":"dev","file":"/path/to/plist"}]
""")
assert(single.count == 1, "Single service parsed (count=1)")
assert(single.first?.name == "redis", "Service name is 'redis'")
assert(single.first?.status == "started", "Service status is 'started'")

// Test 4: Multiple services
let multi = parseBrewJSON("""
[
  {"name":"redis","status":"started","user":"dev","file":"/path/redis.plist"},
  {"name":"postgresql@16","status":"stopped","user":null,"file":"/path/pg.plist"},
  {"name":"nginx","status":"error","user":"dev","file":"/path/nginx.plist"},
  {"name":"mysql","status":"none","user":null,"file":null}
]
""")
assert(multi.count == 4, "Multiple services parsed (count=4)")
assert(multi[0].name == "redis", "First service is redis")
assert(multi[0].status == "started", "Redis status is started")
assert(multi[1].name == "postgresql@16", "Second service is postgresql@16")
assert(multi[1].status == "stopped", "Postgres status is stopped")
assert(multi[2].status == "error", "Nginx status is error")
assert(multi[3].status == "none", "MySQL status is none")

// Test 5: Missing name field
let missingName = parseBrewJSON("""
[{"status":"started"}]
""")
assert(missingName.isEmpty, "Missing name field returns empty")

// Test 6: Missing status field defaults to unknown
let missingStatus = parseBrewJSON("""
[{"name":"redis"}]
""")
assert(missingStatus.count == 1, "Missing status still parses")
assert(missingStatus.first?.status == "unknown", "Missing status defaults to 'unknown'")

// Test 7: Invalid JSON
let invalid = parseBrewJSON("not json at all")
assert(invalid.isEmpty, "Invalid JSON returns empty array")

print("")
print("Results: \(passed) passed, \(failed) failed out of \(passed + failed) tests")

if failed > 0 {
    exit(1)
}
