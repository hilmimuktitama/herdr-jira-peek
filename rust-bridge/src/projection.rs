use serde_json::Value;
use std::fs;
use std::path::Path;

pub fn clean_text(s: &str) -> String {
    s.replace("\r\n", "\n").replace('\r', "\n").chars().filter(|&c| {
        !matches!(c, '\u{0}'..='\u{8}' | '\u{b}' | '\u{c}' | '\u{e}'..='\u{1f}' | '\u{7f}'..='\u{9f}'
            | '\u{200b}'..='\u{200f}' | '\u{202a}'..='\u{202e}' | '\u{2060}'..='\u{206f}' | '\u{feff}')
    }).collect()
}

pub fn metadata(s: &str) -> String {
    let cleaned = clean_text(s);
    let (mut out, mut ws) = (String::with_capacity(cleaned.len()), false);
    for ch in cleaned.chars() {
        if matches!(ch, '\n' | '\r' | '\t') {
            if !ws { out.push(' '); ws = true; }
        } else {
            out.push(ch);
            ws = false;
        }
    }
    out
}

pub fn trim_breaks(s: &str) -> &str { s.trim_end_matches('\n') }

pub fn text_value(v: &Value) -> String {
    match v {
        Value::String(s) => s.clone(),
        Value::Number(_) | Value::Bool(_) => v.to_string(),
        _ => String::new(),
    }
}

pub fn display_value(v: &Value) -> String {
    match v {
        Value::Null => String::new(),
        Value::String(s) => s.clone(),
        Value::Number(_) | Value::Bool(_) => v.to_string(),
        Value::Array(a) => a.iter().map(display_value).filter(|s| !s.is_empty()).collect::<Vec<_>>().join(", "),
        Value::Object(m) => ["displayName", "name", "value", "key", "id"]
            .iter().find_map(|k| m.get(*k).filter(|x| !x.is_null()).map(text_value)).unwrap_or_default(),
    }
}

pub fn field_raw<'a>(issue: &'a Value, id: &str) -> &'a Value {
    if id == "key" { return &issue["key"]; }
    if id == "link" {
        for v in [&issue["link"], &issue["url"]] { if !v.is_null() { return v; } }
        if let Some(f) = issue["fields"].as_object() {
            if let Some(v) = f.get("link").or_else(|| f.get("url")) { return v; }
        }
        return &Value::Null;
    }
    issue["fields"].as_object().and_then(|f| f.get(id)).unwrap_or(&issue[id])
}

pub fn builtin_label(id: &str) -> &str {
    match id {
        "key" => "Key", "summary" => "Summary", "status" => "Status", "assignee" => "Assignee",
        "reporter" => "Reporter", "priority" => "Priority", "issuetype" => "Type", "project" => "Project",
        "created" => "Created", "updated" => "Updated", "duedate" => "Due date", "resolution" => "Resolution",
        "labels" => "Labels", "components" => "Components", "fixVersions" => "Fix versions",
        "versions" => "Affects versions", "parent" => "Parent", "description" => "Description",
        "comments" => "Comments", "issuelinks" => "Linked issues", "attachment" => "Attachments",
        "link" => "Link", _ => id,
    }
}

pub fn field_label(id: &str, labels_csv: &str) -> String {
    labels_csv.split(',').find_map(|p| p.split_once(':').filter(|&(k, v)| k == id && !v.is_empty()).map(|(_, v)| v.to_string()))
        .unwrap_or_else(|| builtin_label(id).to_string())
}

pub fn has_explicit_label(id: &str, labels_csv: &str) -> bool {
    labels_csv.split(',').any(|p| p.split_once(':').is_some_and(|(k, v)| k == id && !v.is_empty()))
}

pub fn human_size(v: &Value) -> String {
    let Some(n) = v.as_f64().filter(|n| *n >= 0.0 && n.is_finite()) else { return String::new(); };
    if n < 1024.0 { format!("{} B", n.floor() as u64) }
    else if n < 1_048_576.0 { format!("{} KB", (n / 1024.0).floor() as u64) }
    else { format!("{} MB", ((n / 1_048_576.0) * 10.0).floor() / 10.0) }
}

pub fn human_date(v: &Value) -> String {
    let d = display_value(v);
    parse_iso_date(&d).unwrap_or_else(|| metadata(&d))
}

fn parse_iso_date(d: &str) -> Option<String> {
    let b = d.as_bytes();
    if b.len() < 20 || !b[..19].is_ascii() || b[4] != b'-' || b[7] != b'-' || b[10] != b'T' || b[13] != b':' || b[16] != b':' { return None; }
    let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
    let month = *months.get(d[5..7].parse::<usize>().ok()?.checked_sub(1)?)?;
    let day: u32 = d[8..10].parse().ok()?;
    let rest = &d[19..];
    let zraw = rest.strip_prefix('.').map_or(rest, |s| s.find(|c: char| !c.is_ascii_digit()).map_or("", |i| &s[i..]));
    let zone = if zraw == "Z" { "UTC".to_string() }
    else if (zraw.starts_with('+') || zraw.starts_with('-')) && (zraw.len() == 5 || (zraw.len() == 6 && zraw.as_bytes()[3] == b':')) {
        let c: String = zraw.chars().filter(|&x| x != ':').collect();
        if c.len() == 5 && c[1..].chars().all(|x| x.is_ascii_digit()) { format!("{}:{}", &c[0..3], &c[3..5]) } else { return None; }
    } else { return None; };
    Some(format!("{day} {month} {}, {} {zone}", &d[0..4], &d[11..16]))
}

fn prefix_lines(s: &str, prefix: &str) -> String {
    s.split('\n').map(|l| if l.is_empty() { String::new() } else { format!("{prefix}{l}") }).collect::<Vec<_>>().join("\n")
}

fn children(v: &Value) -> &[Value] { v.get("content").and_then(Value::as_array).map(Vec::as_slice).unwrap_or(&[]) }

fn adf_inline(v: &Value, md: bool) -> String {
    match v {
        Value::Null => String::new(),
        Value::String(s) => clean_text(s),
        Value::Number(_) | Value::Bool(_) => v.to_string(),
        Value::Array(a) => a.iter().map(|c| adf_inline(c, md)).collect(),
        Value::Object(m) => match m.get("type").and_then(Value::as_str).unwrap_or("") {
            "text" => {
                let t = clean_text(&text_value(m.get("text").unwrap_or(&Value::Null)));
                let href = m.get("marks").and_then(Value::as_array).and_then(|ms| ms.iter().find_map(|x| {
                    (x.get("type").and_then(Value::as_str) == Some("link")).then(|| {
                        x.get("attrs").and_then(|a| a.get("href").or_else(|| a.get("url"))).and_then(Value::as_str).map(clean_text)
                    })?
                }));
                match href {
                    Some(h) if !h.is_empty() && h != t => if md { format!("[{t}]({h})") } else { format!("{t} ({h})") },
                    _ => t,
                }
            }
            "hardBreak" => "\n".into(),
            "mention" => clean_text(&m.get("attrs").and_then(Value::as_object)
                .and_then(|a| a.get("text").or_else(|| a.get("displayName"))).map(text_value)
                .filter(|s| !s.is_empty()).unwrap_or_else(|| "@mention".into())),
            "emoji" => clean_text(&m.get("attrs").and_then(Value::as_object)
                .and_then(|a| a.get("text").or_else(|| a.get("shortName")).or_else(|| a.get("shortcode")))
                .map(text_value).unwrap_or_default()),
            "inlineCard" | "blockCard" | "link" => clean_text(&m.get("text")
                .or_else(|| m.get("attrs").and_then(Value::as_object).and_then(|a| a.get("text").or_else(|| a.get("url")).or_else(|| a.get("href"))))
                .map(text_value).unwrap_or_default()),
            _ => m.get("content").and_then(Value::as_array)
                .map(|a| a.iter().map(|c| adf_inline(c, md)).collect())
                .unwrap_or_else(|| if md { String::new() } else { "[Unsupported content]".into() }),
        },
    }
}

pub fn render_adf(v: &Value, md: bool) -> String {
    match v {
        Value::Null => String::new(),
        Value::String(s) => clean_text(s),
        Value::Number(_) | Value::Bool(_) => v.to_string(),
        Value::Array(a) => a.iter().map(|c| render_adf(c, md)).collect(),
        Value::Object(m) => {
            let join_ch = |node: &Value| children(node).iter().map(|c| render_adf(c, md)).collect::<String>();
            match m.get("type").and_then(Value::as_str).unwrap_or("") {
                "text" | "hardBreak" | "mention" | "emoji" | "inlineCard" | "link" => adf_inline(v, md),
                "media" => {
                    let name = m.get("attrs").and_then(Value::as_object)
                        .and_then(|a| a.get("alt").or_else(|| a.get("filename")).or_else(|| a.get("name")))
                        .map(|x| clean_text(&text_value(x))).unwrap_or_default();
                    let lower = name.to_ascii_lowercase();
                    let is_img = [".png", ".jpg", ".jpeg", ".gif", ".webp", ".svg"].iter().any(|e| lower.ends_with(e));
                    let lbl = if name.is_empty() { "[Image]".into() } else if !md && is_img { format!("[Image: {name}]") } else { format!("[Attachment: {name}]") };
                    format!("{lbl}\n\n")
                }
                "mediaSingle" | "mediaGroup" | "listItem" | "doc" => join_ch(v),
                "blockCard" => format!("{}\n\n", adf_inline(v, md)),
                "paragraph" => format!("{}\n\n", join_ch(v)),
                "heading" => {
                    let lvl = m.get("attrs").and_then(|a| a.get("level")).and_then(Value::as_u64).unwrap_or(if md { 2 } else { 1 }).clamp(1, 6) as usize;
                    format!("{} {}\n\n", "#".repeat(lvl), join_ch(v))
                }
                "bulletList" => format!("{}\n\n", children(v).iter().map(|it| prefix_lines(trim_breaks(&join_ch(it)), "- ")).collect::<Vec<_>>().join("\n")),
                "orderedList" => {
                    let start = m.get("attrs").and_then(|a| a.get("order")).and_then(Value::as_i64).unwrap_or(1);
                    let items = children(v).iter().enumerate().map(|(index, item)| {
                        let number = i128::from(start) + index as i128;
                        prefix_lines(trim_breaks(&join_ch(item)), &format!("{number}. "))
                    }).collect::<Vec<_>>();
                    format!("{}\n\n", items.join("\n"))
                }
                "blockquote" => format!("{}\n\n", prefix_lines(trim_breaks(&join_ch(v)), "> ")),
                "codeBlock" => {
                    let inner = join_ch(v);
                    if md { format!("```\n{}\n```\n\n", trim_breaks(&inner)) } else { format!("{}\n\n", prefix_lines(trim_breaks(&inner), "    ")) }
                }
                "tableRow" => format!("{}\n\n", children(v).iter().map(|c| trim_breaks(&render_adf(c, md)).to_string()).collect::<Vec<_>>().join(" | ")),
                _ => m.get("content").and_then(Value::as_array)
                    .map(|a| a.iter().map(|c| render_adf(c, md)).collect())
                    .unwrap_or_else(|| if md { String::new() } else { "[Unsupported content]".into() }),
            }
        }
    }
}

pub fn branch_slug(key: &str, summary: &str) -> String {
    let (ck, cs) = (slug_part(key, true), slug_part(summary, false));
    let full = if cs.is_empty() { ck.clone() } else { format!("{ck}-{cs}") };
    if full.len() <= 60 { return full; }
    let cut = &full[..60];
    if full.as_bytes().get(60) == Some(&b'-') { return cut.trim_end_matches('-').into(); }
    if let Some(pos) = cut.rfind('-') {
        let wc = cut[..pos].trim_end_matches('-');
        if wc.len() >= ck.len() { return wc.into(); }
    }
    cut.trim_end_matches('-').into()
}

fn slug_part(s: &str, keep_dash: bool) -> String {
    let (mut out, mut dash) = (String::new(), false);
    for ch in s.chars().map(|c| c.to_ascii_lowercase()) {
        if ch.is_ascii_alphanumeric() { out.push(ch); dash = false; }
        else if ((keep_dash && ch == '-') || !dash) && !out.is_empty() && !dash { out.push('-'); dash = true; }
    }
    out.trim_matches('-').into()
}

pub fn validate_key(key: &str) -> bool {
    let Some((proj, num)) = key.split_once('-') else { return false; };
    let mut c = proj.chars();
    c.next().is_some_and(|f| f.is_ascii_uppercase())
        && c.all(|x| x.is_ascii_uppercase() || x.is_ascii_digit() || x == '_')
        && !num.is_empty() && num.chars().all(|x| x.is_ascii_digit())
}

pub fn metadata_row_from_doc(doc: &Value, requested_key: &str, fields_csv: &str, backend: &str) -> Option<String> {
    let issues: Vec<&Value> = if backend == "rest" {
        doc.get("issues").and_then(Value::as_array)
            .map(|a| a.iter().filter(|x| x.is_object() && x.get("fields").is_some_and(Value::is_object)).collect())
            .unwrap_or_default()
    } else if let Some(a) = doc.as_array() {
        a.iter().collect()
    } else if let Some(a) = doc.get("data").and_then(Value::as_array) {
        a.iter().collect()
    } else if let Some(a) = doc.get("data").and_then(|d| d.get("items")).and_then(Value::as_array) {
        a.iter().filter(|x| x.get("ok").and_then(Value::as_bool) == Some(true)).filter_map(|x| x.get("data").filter(|d| d.is_object())).collect()
    } else if let Some(d) = doc.get("data").filter(|d| d.is_object()) {
        vec![d]
    } else if doc.is_object() {
        vec![doc]
    } else {
        vec![]
    };
    let issue = issues.into_iter().find(|i| requested_key.is_empty() || i.get("key").and_then(Value::as_str) == Some(requested_key))?;
    let mut cols = vec![metadata(&text_value(&issue["key"]))];
    for id in fields_csv.split(',').filter(|s| !s.is_empty()) {
        let raw = field_raw(issue, id);
        let text = if raw.get("type").and_then(Value::as_str) == Some("doc") {
            picker_adf_text(raw)
        } else {
            display_value(raw)
        };
        let safe = text.replace(
            |c: char| matches!(c, '\u{0}'..='\u{8}' | '\u{b}' | '\u{c}' | '\u{e}'..='\u{1f}' | '\u{7f}'..='\u{9f}'),
            " ",
        );
        let mut val = metadata(&safe);
        if val.is_empty() && id == "status" { val = "?".into(); }
        cols.push(val);
    }
    Some(cols.join("\t"))
}

fn picker_adf_text(node: &Value) -> String {
    if let Some(nodes) = node.as_array() {
        return nodes.iter().map(picker_adf_text).collect::<Vec<_>>().join(" ");
    }
    match node.get("type").and_then(Value::as_str) {
        Some("text") => text_value(&node["text"]),
        Some("hardBreak") => " ".into(),
        _ if node.is_object() => node.get("content").filter(|v| v.is_array())
            .map(picker_adf_text).unwrap_or_default(),
        _ => text_value(node),
    }
}

const ALLOWED_KEYS: &[&str] = &[
    "JIRA_BASE", "JIRA_SITE", "JIRA_BACKEND", "JIRA_CLOUD_ID", "JIRA_NETRC_FILE",
    "JIRA_PROJECTS", "CACHE_TTL_MIN", "MAX_CANDIDATES", "PICKER_LAYOUT", "VIEWER_PLACEMENT",
    "SOURCE_HIGHLIGHT", "KEY_RE", "PICKER_FIELDS", "PREVIEW_FIELDS", "READER_FIELDS",
    "FIELD_LABELS", "COLOR_THEME", "TEXT_STYLE",
];

pub fn parse_config_file(path: &Path) -> Result<Vec<(String, String)>, String> {
    if fs::symlink_metadata(path).map(|m| m.file_type().is_symlink()).unwrap_or(false) {
        return Err("config.sh must not be a symlink".into());
    }
    let content = fs::read_to_string(path).map_err(|_| "could not read config.sh as UTF-8")?;
    let mut pairs = Vec::new();
    for line in content.lines() {
        let t = line.trim_start();
        if t.is_empty() || t.starts_with('#') { continue; }
        let Some((k, raw)) = t.split_once('=') else { return Err("config.sh may contain only Peek for Jira setting assignments".into()); };
        if !ALLOWED_KEYS.contains(&k) { return Err("config.sh may contain only Peek for Jira setting assignments".into()); }
        let r = raw.trim();
        let v = if r.len() >= 2 && ((r.starts_with('\'') && r.ends_with('\'')) || (r.starts_with('"') && r.ends_with('"'))) { &r[1..r.len()-1] }
            else if r.contains('\'') || r.contains('"') { return Err(format!("invalid {k} assignment in config.sh")); }
            else { r };
        if k == "COLOR_THEME" {
            if !matches!(v, "terminal" | "ocean" | "warm" | "mono") {
                return Err("COLOR_THEME is no longer supported; remove it from config.sh".into());
            }
            continue;
        }
        pairs.push((k.to_string(), v.to_string()));
    }
    Ok(pairs)
}

pub fn shell_quote(s: &str) -> String { format!("'{}'", s.replace('\'', "'\\''")) }

pub fn extract_json_error(v: &Value) -> Option<String> {
    let msg = |x: &Value| x.as_str().map(str::to_string).or_else(|| x.get("message").and_then(Value::as_str).map(str::to_string));
    let obj = v.as_object()?;
    for k in ["error", "message"] {
        if let Some(m) = obj.get(k).and_then(msg).filter(|s| !s.is_empty()) { return Some(m); }
    }
    match obj.get("errors") {
        Some(Value::Array(a)) => a.iter().find_map(msg).filter(|s| !s.is_empty()),
        Some(Value::Object(_)) => obj.get("errors").and_then(msg).filter(|s| !s.is_empty()),
        _ => None,
    }
}

pub fn sanitize_error_line(raw: &str) -> Option<String> {
    let first = raw.lines().next()?;
    let has_secret = |s: &str| {
        let l = s.to_ascii_lowercase();
        ["token", "password", "passwd", "secret", "credential", "cookie", "authorization", "bearer", "basic", "api_key", "api-key", "api key"]
            .iter().any(|w| l.contains(w))
    };
    if has_secret(first) { return None; }
    let cleaned: String = first.replace('\t', " ").chars().filter(|c| !c.is_control()).collect();
    let redacted = cleaned.split_whitespace().map(|tok| {
        if tok.starts_with("http://") || tok.starts_with("https://") { "[url]" }
        else if tok.contains('/') || (tok.len() >= 3 && tok.as_bytes()[0].is_ascii_alphabetic() && tok.as_bytes()[1] == b':' && tok.as_bytes()[2] == b'\\') { "[path]" }
        else { tok }
    }).collect::<Vec<_>>().join(" ");
    let out: String = redacted.trim().chars().take(200).collect();
    if out.is_empty() || out.contains('/') || out.contains('\\') || has_secret(&out) || out.chars().any(|c| !c.is_ascii_graphic() && c != ' ') {
        return None;
    }
    Some(out)
}

pub fn is_field_id(id: &str) -> bool {
    matches!(id, "summary"|"status"|"assignee"|"reporter"|"priority"|"issuetype"|"project"|"created"|"updated"|"duedate"|"resolution"|"labels"|"components"|"fixVersions"|"versions"|"parent")
        || id.strip_prefix("customfield_").is_some_and(|n| !n.is_empty() && n.bytes().all(|b| b.is_ascii_digit()))
}
pub fn is_detail_field(id: &str) -> bool {
    id != "summary" && (matches!(id, "description"|"comments"|"link"|"issuelinks"|"attachment") || is_field_id(id))
}
pub fn validate_field_list(scope: &str, val: &str) -> bool {
    if !matches!(scope, "picker"|"preview"|"reader") { return false; }
    if val.is_empty() { return true; }
    if val.starts_with(',') || val.ends_with(',') || val.contains(",,") || !val.bytes().all(|b| b.is_ascii_alphanumeric() || matches!(b, b'_'|b','|b'-')) { return false; }
    let mut seen = Vec::new();
    for f in val.split(',') {
        let ok = if scope == "picker" { is_field_id(f) } else { is_detail_field(f) };
        if !ok || seen.contains(&f) { return false; }
        seen.push(f);
    }
    true
}
pub fn validate_labels(val: &str) -> bool {
    if val.is_empty() { return true; }
    if val.starts_with(',') || val.ends_with(',') || val.contains(",,") { return false; }
    let mut seen = Vec::new();
    for pair in val.split(',') {
        let Some((f, l)) = pair.split_once(':') else { return false; };
        if !(is_field_id(f) || matches!(f, "description"|"comments"|"link"|"issuelinks"|"attachment")) || l.trim().is_empty()
            || !l.bytes().all(|b| b.is_ascii_alphanumeric() || matches!(b, b'_'|b'.'|b' '|b'-')) || seen.contains(&f) { return false; }
        seen.push(f);
    }
    true
}
