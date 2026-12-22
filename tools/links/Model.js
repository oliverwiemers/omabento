.pragma library

// Takes tracking parameters off web links. The QML engine has no URL class,
// so this works on the text: what stays keeps its order and its encoding.

// Parameters that only ever track, on any site. A trailing * is a prefix.
var ANYWHERE = [
  "utm_*", "ga_source", "ga_medium", "ga_term", "ga_content", "ga_campaign", "_ga", "_gl",
  "gclid", "gclsrc", "dclid", "gbraid", "wbraid", "gad_source", "gad_campaignid", "srsltid",
  "fbclid", "fb_action_ids", "fb_action_types", "fb_source", "fb_ref", "mibextid",
  "msclkid", "twclid", "ttclid", "li_fat_id", "igshid", "igsh", "yclid", "ysclid", "_openstat",
  "mc_cid", "mc_eid", "mkt_tok", "_hsenc", "_hsmi", "__hssc", "__hstc", "__hsfp", "hsctatracking",
  "ml_subscriber", "ml_subscriber_hash", "oly_anon_id", "oly_enc_id", "vero_id", "vero_conv",
  "rb_clickid", "wickedid", "irclickid", "irgwc", "matomo_*", "mtm_*", "piwik_*", "pk_campaign", "pk_kwd",
  "pk_source", "pk_medium", "pk_content", "wt_mc", "wt.mc_id", "at_campaign", "at_medium", "xtor"
]

// Parameters whose names are too ordinary to drop everywhere. A site matches
// itself and its subdomains; "name.*" matches any country's domain.
var SITES = [
  { host: "youtube.com", drop: ["si", "feature", "pp", "ab_channel", "embeds_referring_euri", "source_ve_path"] },
  { host: "youtu.be", drop: ["si", "feature", "pp"] },
  { host: "spotify.com", drop: ["si", "sp_cid", "_branch_match_id", "_branch_referrer"] },
  { host: "twitter.com", drop: ["s", "t", "ref_src", "ref_url"] },
  { host: "x.com", drop: ["s", "t", "ref_src", "ref_url"] },
  { host: "instagram.com", drop: ["ig_rid", "ig_web_copy_link"] },
  { host: "threads.net", drop: ["xmt", "slof"] },
  { host: "facebook.com", drop: ["__cft__*", "__tn__", "eav", "paipv", "rdid", "share_url", "ref", "hc_ref", "fref"] },
  { host: "tiktok.com", drop: ["_t", "_r", "is_from_webapp", "sender_device", "sender_web_id", "web_id", "share_app_id", "share_link_id", "tt_from", "u_code", "preview_pb", "timestamp"] },
  { host: "reddit.com", drop: ["share_id", "rdt", "ref", "ref_source", "correlation_id"] },
  { host: "linkedin.com", drop: ["trk", "trkinfo", "trackingid", "lipi", "refid", "midtoken", "midsig", "trkemail", "eid", "otptoken", "rcm"] },
  { host: "google.*", drop: ["ved", "ei", "sca_esv", "sca_upv", "sxsrf", "gs_lp", "gs_lcp", "gs_lcrp", "gs_ssp", "sclient", "uact", "oq", "aqs", "sourceid", "biw", "bih", "iflsig", "rlz", "usg", "sa", "cshid"] },
  { host: "bing.com", drop: ["form", "cvid", "sk", "sp", "ghc", "lq", "pq", "sc", "qs", "ghsh", "ghacc", "ghpl", "msockid"] },
  { host: "duckduckgo.com", drop: ["t", "atb"] },
  { host: "amazon.*", drop: ["pd_rd_*", "pf_rd_*", "ref", "ref_", "qid", "sr", "sprefix", "crid", "dib", "dib_tag", "content-id", "_encoding", "keywords", "psc", "cv_ct_cx", "camp", "creative", "creativeasin", "linkcode", "linkid", "ascsubtag", "social_share", "smid_ref"] },
  { host: "ebay.*", drop: ["_trkparms", "_trksid", "_from", "mkevt", "mkcid", "mkrid", "campid", "toolid", "customid", "amdata", "itmprp", "itmmeta"] },
  { host: "aliexpress.*", drop: ["spm", "scm", "algo_*", "aff_*", "pvid", "pdp_*", "gps-id", "curpageloguid", "utparam-url", "sk"] },
  { host: "etsy.com", drop: ["click_key", "click_sum", "organic_search_click", "ga_*", "ref", "frs", "sts", "content_source"] },
  { host: "medium.com", drop: ["source", "sk_ref"] },
  { host: "substack.com", drop: ["r", "triedredirect", "showwelcomeonshare", "isfreemail"] },
  { host: "netflix.com", drop: ["trackid", "tctx", "trkid", "jbp"] },
  { host: "imdb.com", drop: ["ref_", "pf_rd_*"] },
  { host: "twitch.tv", drop: ["tt_medium", "tt_content", "referrer"] },
  { host: "bilibili.com", drop: ["spm_id_from", "from_source", "vd_source", "share_source", "share_medium", "share_plat", "share_session_id", "share_tag", "bbid", "ts"] }
]

// Links that only pass you on to the one in a parameter.
var REDIRECTS = [
  { host: "google.*", path: /^\/url$/, keys: ["url", "q"] },
  { host: "l.facebook.com", path: /^\/l\.php$/, keys: ["u"] },
  { host: "lm.facebook.com", path: /^\/l\.php$/, keys: ["u"] },
  { host: "l.instagram.com", path: /^\/?$/, keys: ["u"] },
  { host: "youtube.com", path: /^\/redirect$/, keys: ["q"] },
  { host: "out.reddit.com", path: /^/, keys: ["url"] },
  { host: "duckduckgo.com", path: /^\/l\/?$/, keys: ["uddg"] },
  { host: "linkedin.com", path: /^\/redir\/redirect\/?$/, keys: ["url"] },
  { host: "safelinks.protection.outlook.com", path: /^/, keys: ["url"] },
  { host: "steamcommunity.com", path: /^\/linkfilter\/?$/, keys: ["u", "url"] }
]

var MAX_LENGTH = 8192

function decode(text) {
  try { return decodeURIComponent(text.replace(/\+/g, " ")) } catch (e) { return text }
}

function hostMatches(host, pattern) {
  if (pattern.slice(-2) === ".*") {
    // google.* is google.de and www.google.co.uk, not google.evil.com:
    // at most a short second level may stand before the country.
    var name = pattern.slice(0, -2).replace(/\./g, "\\.")
    return new RegExp("(^|\\.)" + name + "\\.([a-z]{2,3}|(com?|org|net)\\.[a-z]{2})$").test(host)
  }
  return host === pattern || host.slice(-pattern.length - 1) === "." + pattern
}

function listed(name, list) {
  for (var i = 0; i < list.length; i++) {
    var entry = list[i]
    if (entry.slice(-1) === "*" ? name.indexOf(entry.slice(0, -1)) === 0 : name === entry) return true
  }
  return false
}

// null for anything but a single http(s) link.
function split(text) {
  var source = String(text || "").trim()
  if (source.length > MAX_LENGTH || /\s/.test(source)) return null
  var parts = source.match(/^(https?):\/\/([^\/?#]+)([^?#]*)(?:\?([^#]*))?(#.*)?$/i)
  if (!parts) return null
  var host = parts[2].replace(/^.*@/, "").replace(/:\d+$/, "").toLowerCase()
  if (!host) return null
  return {
    origin: parts[1] + "://" + parts[2], host: host, path: parts[3] || "",
    pairs: parts[4] ? parts[4].split("&").filter(function(pair) { return pair !== "" }) : [],
    query: parts[4] !== undefined, fragment: parts[5] || ""
  }
}

function pairName(pair) { return decode(pair.split("=")[0]) }

function redirectTarget(url) {
  for (var i = 0; i < REDIRECTS.length; i++) {
    var rule = REDIRECTS[i]
    if (!hostMatches(url.host, rule.host) || !rule.path.test(url.path)) continue
    for (var k = 0; k < rule.keys.length; k++) {
      for (var p = 0; p < url.pairs.length; p++) {
        if (pairName(url.pairs[p]) !== rule.keys[k]) continue
        var target = decode(url.pairs[p].slice(url.pairs[p].indexOf("=") + 1))
        if (split(target)) return target
      }
    }
  }
  return ""
}

// { valid, url, removed, unwrapped, changed }
function clean(text) {
  var source = String(text || "").trim()
  var result = { valid: false, url: source, removed: [], unwrapped: false, changed: false }
  var url = split(source)
  if (!url) return result
  result.valid = true

  // A redirect can lead to another; three deep is plenty.
  for (var depth = 0; depth < 3; depth++) {
    var target = redirectTarget(url)
    if (!target) break
    url = split(target)
    source = target.trim()
    result.unwrapped = true
  }

  var drop = ANYWHERE
  for (var i = 0; i < SITES.length; i++)
    if (hostMatches(url.host, SITES[i].host)) drop = drop.concat(SITES[i].drop)

  var kept = url.pairs.filter(function(pair) {
    var name = pairName(pair)
    if (!listed(name.toLowerCase(), drop)) return true
    if (result.removed.indexOf(name) === -1) result.removed.push(name)
    return false
  })

  // Amazon also tracks in the path: /dp/B000/ref=sr_1_1
  var path = url.path
  if (hostMatches(url.host, "amazon.*") && /\/ref=[^\/]*$/.test(path)) {
    path = path.replace(/\/ref=[^\/]*$/, "")
    if (result.removed.indexOf("ref") === -1) result.removed.push("ref")
  }

  // Untouched links come back exactly as they were, stray "&" and all.
  result.url = result.removed.length === 0 ? source
    : url.origin + path + (kept.length > 0 ? "?" + kept.join("&") : "") + url.fragment
  result.changed = result.url !== String(text || "").trim()
  return result
}
