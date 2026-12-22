.pragma library

function parse(text) {
  var raw = null
  try { raw = JSON.parse(String(text || "")) } catch (e) { return null }
  if (!raw || !Array.isArray(raw.ports)) return null
  return raw.ports.filter(function(entry) {
    return entry && typeof entry.port === "number" && (entry.protocol === "tcp" || entry.protocol === "udp")
  }).map(function(entry) {
    var pid = Number(entry.pid) || 0
    return {
      key: entry.protocol + ":" + entry.port + ":" + (pid || String(entry.unit || "") + String(entry.user || "")),
      port: entry.port, protocol: entry.protocol, pid: pid, start: Number(entry.start) || 0,
      name: String(entry.name || ""), command: String(entry.command || ""), unit: String(entry.unit || ""),
      user: String(entry.user || ""), mine: entry.mine === true, guarded: entry.guarded === true,
      addresses: Array.isArray(entry.addresses) ? entry.addresses.map(String) : []
    }
  })
}

// [fe80::1]%eth0 and 127.0.0.53%lo without brackets or interface.
function bare(address) {
  return String(address || "").replace(/%.*$/, "").replace(/^\[|\]$/g, "")
}

// "local" when only this machine can reach it, "all" when any network can,
// else "some": one interface, such as a VPN's.
function scope(addresses) {
  var local = true
  for (var i = 0; i < addresses.length; i++) {
    var address = bare(addresses[i])
    if (address === "*" || address === "0.0.0.0" || address === "::") return "all"
    if (!/^127\./.test(address) && address !== "::1" && !/^::ffff:127\./.test(address)) local = false
  }
  return local && addresses.length > 0 ? "local" : "some"
}

// The first one that isn't this machine's own, and how many more there are.
function addressText(addresses) {
  var others = addresses.filter(function(address) { return scope([address]) !== "local" })
  var first = bare(others.length > 0 ? others[0] : addresses[0])
  return first + (addresses.length > 1 ? " +" + (addresses.length - 1) : "")
}

// Something a browser can be pointed at. A port bound to one address only
// answers there.
function url(row) {
  if (row.protocol !== "tcp") return ""
  var here = row.addresses.some(function(address) { return scope([address]) !== "some" })
  if (here) return "http://localhost:" + row.port
  var address = bare(row.addresses[0])
  if (address === "") return ""
  return "http://" + (address.indexOf(":") !== -1 ? "[" + address + "]" : address) + ":" + row.port
}
