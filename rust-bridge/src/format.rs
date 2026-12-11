use crate::projection::*;
use serde_json::Value;

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum TextStyle { Bold, Plain, NoColor }

fn scalar_text(id: &str, raw: &Value) -> String {
    let fallback = match id { "status" => "(unknown)", "assignee" => "unassigned", "summary" => "(no summary)", _ => "(not available)" };
    let base = if raw.is_null() { fallback.to_string() } else {
        let d = clean_text(&display_value(raw));
        if d.is_empty() { fallback.to_string() } else { d }
    };
    if matches!(id, "created" | "updated" | "duedate" | "resolution") { human_date(&Value::String(base)) } else { metadata(&base) }
}

fn valid_objects(v: &Value) -> Vec<&Value> {
    v.as_array().map(|a| a.iter().filter(|x| x.is_object()).collect()).unwrap_or_default()
}

fn format_issuelinks(issue: &Value, title: &str) -> Vec<String> {
    let links = valid_objects(field_raw(issue, "issuelinks"));
    if links.is_empty() { return vec![format!("{title} (0)")]; }
    let mut lines = vec![format!("{title} ({})", links.len())];
    for link in links {
        let (rel, target) = if link.get("outwardIssue").is_some_and(Value::is_object) {
            (metadata(&text_value(&link["type"]["outward"])), &link["outwardIssue"])
        } else if link.get("inwardIssue").is_some_and(Value::is_object) {
            (metadata(&text_value(&link["type"]["inward"])), &link["inwardIssue"])
        } else { continue; };
        let rel = if rel.is_empty() { "relates to".into() } else { rel };
        let key = { let k = metadata(&text_value(&target["key"])); if k.is_empty() { "(unknown)".into() } else { k } };
        let (sum, st) = (metadata(&display_value(&target["fields"]["summary"])), metadata(&display_value(&target["fields"]["status"])));
        let mut line = format!("- {rel} {key}");
        if !sum.is_empty() { line.push_str(&format!(": {sum}")); }
        if !st.is_empty() { line.push_str(&format!(" [{st}]")); }
        lines.push(line);
    }
    lines.push(String::new());
    lines
}

fn format_attachments(issue: &Value, title: &str) -> Vec<String> {
    let atts = valid_objects(field_raw(issue, "attachment"));
    if atts.is_empty() { return vec![format!("{title} (0)")]; }
    let mut lines = vec![format!("{title} ({})", atts.len())];
    for att in atts {
        let raw_name = att.get("filename").or_else(|| att.get("name")).unwrap_or(&Value::Null);
        let name = { let n = metadata(&text_value(raw_name)); if n.is_empty() { "(unnamed)".into() } else { n } };
        let sz = human_size(att.get("size").unwrap_or(&Value::Null));
        lines.push(if sz.is_empty() { format!("- {name}") } else { format!("- {name} ({sz})") });
    }
    lines.push(String::new());
    lines
}

fn format_comments(comments: &[&Value], title: &str) -> Vec<String> {
    if comments.is_empty() { return vec![format!("{title} (0)")]; }
    let mut lines = vec![format!("{title} ({})", comments.len())];
    for c in comments {
        let author = metadata(&display_value(c.get("author").unwrap_or(&Value::Null)));
        let created = human_date(c.get("created").unwrap_or(&Value::Null));
        let bv = c.get("body").or_else(|| c.get("fields").and_then(|f| f.get("body"))).unwrap_or(&Value::Null);
        lines.push(format!("{author}  {created}"));
        lines.extend(trim_breaks(&render_adf(bv, false)).split('\n').map(str::to_string));
        lines.push(String::new());
    }
    lines
}

pub fn render_issue_lines(issue: &Value, url: &str, fields: &[&str], labels_csv: &str) -> Vec<String> {
    let key = { let r = field_raw(issue, "key"); if r.is_null() { "(unknown)".into() } else { metadata(&text_value(r)) } };
    let (status, summary, assignee, updated) = (
        scalar_text("status", field_raw(issue, "status")),
        scalar_text("summary", field_raw(issue, "summary")),
        scalar_text("assignee", field_raw(issue, "assignee")),
        scalar_text("updated", field_raw(issue, "updated")),
    );
    let raw_updated = { let d = display_value(field_raw(issue, "updated")); if d.is_empty() { "(not available)".into() } else { metadata(&d) } };
    let description = trim_breaks(&render_adf(field_raw(issue, "description"), false)).to_string();
    let comments = valid_objects(field_raw(issue, "comments"));

    let has_override = fields.iter().filter(|&&id| id != "key" && id != "summary").any(|id| has_explicit_label(id, labels_csv));
    let default_preview = !has_override && fields == ["status", "assignee", "updated", "description", "comments"];
    let default_reader = !has_override && fields == ["status", "assignee", "updated", "link", "description", "comments"];
    let default_layout = default_preview || default_reader;

    let mut out = vec![if default_layout && fields.contains(&"status") { format!("{key} · {status}") } else { key }, summary];
    if default_layout {
        out.push(format!("{assignee} · Updated {updated}"));
        if default_reader {
            out.push(format!("UPDATED   {raw_updated}"));
            out.push(format!("LINK      {}", metadata(url)));
        }
        out.push(String::new());
        if description.is_empty() && comments.is_empty() {
            out.push("No description or comments.".into());
        } else {
            if !description.is_empty() {
                out.push(field_label("description", labels_csv));
                out.extend(description.split('\n').map(str::to_string));
                out.push(String::new());
            }
            if !comments.is_empty() { out.extend(format_comments(&comments, &field_label("comments", labels_csv))); }
        }
        return out;
    }

    let mut pending_meta: Vec<String> = Vec::new();
    for &id in fields.iter().filter(|&&id| id != "key" && id != "summary") {
        let is_rich = field_raw(issue, id).get("type").and_then(Value::as_str) == Some("doc");
        if matches!(id, "description" | "comments" | "issuelinks" | "attachment") || is_rich {
            if !pending_meta.is_empty() { out.push(pending_meta.join(" · ")); pending_meta.clear(); }
            let title = field_label(id, labels_csv);
            match id {
                "description" => if description.is_empty() { out.push(format!("{title}: (not available)")); } else {
                    out.push(title); out.extend(description.split('\n').map(str::to_string)); out.push(String::new());
                },
                "comments" => out.extend(format_comments(&comments, &title)),
                "issuelinks" => out.extend(format_issuelinks(issue, &title)),
                "attachment" => out.extend(format_attachments(issue, &title)),
                _ => {
                    let rich = trim_breaks(&render_adf(field_raw(issue, id), false)).to_string();
                    if rich.is_empty() { out.push(format!("{title}: (not available)")); } else {
                        out.push(title); out.extend(rich.split('\n').map(str::to_string)); out.push(String::new());
                    }
                }
            }
        } else {
            let raw_val = if id == "link" { Value::String(url.into()) } else { field_raw(issue, id).clone() };
            let s = scalar_text(id, &raw_val);
            let val_text = if s == "(not available)" { "—".into() } else { s };
            if has_explicit_label(id, labels_csv) || !matches!(id, "status" | "assignee" | "priority") {
                pending_meta.push(format!("{}: {val_text}", field_label(id, labels_csv)));
            } else {
                pending_meta.push(val_text);
            }
        }
    }
    if !pending_meta.is_empty() { out.push(pending_meta.join(" · ")); }
    out.push(String::new());
    out
}

fn is_heading(nr: usize, text: &str, labels_csv: &str) -> bool {
    let hashes = text.bytes().take_while(|&b| b == b'#').count();
    let md_h = (1..=6).contains(&hashes) && text.as_bytes().get(hashes) == Some(&b' ');
    let counted = |p: &str| text.strip_prefix(p).and_then(|r| r.strip_prefix(" (")).and_then(|r| r.strip_suffix(')'))
        .is_some_and(|n| !n.is_empty() && n.bytes().all(|b| b.is_ascii_digit()));
    nr <= 2 || text == "Description" || md_h || counted("Comments") || counted("Linked issues") || counted("Attachments")
        || labels_csv.split(',').filter_map(|p| p.split_once(':')).any(|(_, l)| !l.is_empty() && (text == l || text.starts_with(&format!("{l} ("))))
}

fn is_muted_meta(nr: usize, text: &str) -> bool {
    if (nr == 3 && text.contains("Updated ")) || text.starts_with("UPDATED   ") || text.starts_with("LINK      ") { return true; }
    text.split_once("  ").and_then(|(_, r)| r.split_once(", ")).is_some_and(|(d, t)| {
        t.len() >= 5 && t.as_bytes()[2] == b':'
            && ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"].iter().any(|m| d.contains(m))
    })
}

fn display_end(text: &str, start: usize) -> usize {
    text.bytes().fold(start, |column, byte| {
        column + if byte == b'\t' { 8 - column % 8 } else { 1 }
    })
}

fn display_length(text: &str) -> usize {
    display_end(text, 0)
}

pub fn wrap_and_style(lines: &[String], width: usize, bounded: bool, style: TextStyle, labels_csv: &str) -> String {
    let width = width.max(1);
    let end = lines.iter().rposition(|line| !line.is_empty()).map_or(0, |i| i + 1);
    let mut out = String::new();
    let emit = |buf: &mut String, nr: usize, s: &str| {
        if style == TextStyle::Bold {
            if is_heading(nr, s, labels_csv) { buf.push_str(&format!("\x1b[1m{s}\x1b[0m\n")); return; }
            if is_muted_meta(nr, s) { buf.push_str(&format!("\x1b[2m{s}\x1b[0m\n")); return; }
        }
        buf.push_str(s); buf.push('\n');
    };
    for (idx, line) in lines[..end].iter().enumerate() {
        let nr = idx + 1;
        if display_length(line) <= width { emit(&mut out, nr, line); continue; }
        let rest = line.trim_start_matches([' ', '\t']);
        let indent = &line[..line.len() - rest.len()];
        let hashes = rest.bytes().take_while(|&byte| byte == b'#').count();
        let hanging = if rest.starts_with("- ") || rest.starts_with("* ") || rest.starts_with("+ ") {
            2
        } else if (1..=6).contains(&hashes) && rest.as_bytes().get(hashes) == Some(&b' ') {
            hashes + 1
        } else {
            0
        };
        let (mut first, mut cont, mut body) = if let Some(quote) = rest.strip_prefix("> ") {
            (format!("{indent}> "), format!("{indent}> "), quote)
        } else {
            (format!("{indent}{}", &rest[..hanging]), format!("{indent}{}", " ".repeat(hanging)), &rest[hanging..])
        };

        let prefix_limit = if bounded { width.saturating_sub(3) } else { width };
        if display_length(&first) >= prefix_limit { first.clear(); cont.clear(); }
        if display_length(&cont) >= prefix_limit { cont.clear(); }

        let (mut cur, mut has) = (first, false);
        while !body.is_empty() {
            let next = body.trim_start_matches([' ', '\t']);
            let mut sep = &body[..body.len() - next.len()];
            let word_end = next.find([' ', '\t']).unwrap_or(next.len());
            let word = &next[..word_end];
            body = &next[word_end..];
            if word.is_empty() { break; }
            if has && display_end(sep, display_length(&cur)) + word.len() > width {
                emit(&mut out, nr, &cur);
                cur = cont.clone();
                has = false;
            }
            if !has { sep = ""; }
            let column = display_length(&cur);
            let available = width.saturating_sub(column);
            if display_end(sep, column) - column + word.len() <= available {
                cur.push_str(sep); cur.push_str(word); has = true;
            } else if !bounded && !word.is_ascii() {
                // The pager can wrap the intact word. Keep its list, quote, or code prefix.
                cur.push_str(word);
                emit(&mut out, nr, &cur);
                cur = cont.clone();
                has = false;
            } else {
                let mut rem = word;
                while !rem.is_empty() {
                    let mut split = width.saturating_sub(display_length(&cur)).min(rem.len());
                    while !rem.is_char_boundary(split) { split -= 1; }
                    if split == 0 { split = rem.chars().next().unwrap().len_utf8(); }
                    cur.push_str(&rem[..split]); rem = &rem[split..]; has = true;
                    if !rem.is_empty() { emit(&mut out, nr, &cur); cur = cont.clone(); has = false; }
                }
            }
        }
        if has { emit(&mut out, nr, &cur); }
    }
    out
}

pub fn render_markdown(issue: &Value, fallback_key: &str, url: &str) -> String {
    let key = { let k = metadata(&text_value(field_raw(issue, "key"))); if k.is_empty() { metadata(fallback_key) } else { k } };
    let (summary, status, assignee, updated) = (
        metadata(&display_value(field_raw(issue, "summary"))), metadata(&display_value(field_raw(issue, "status"))),
        metadata(&display_value(field_raw(issue, "assignee"))), metadata(&display_value(field_raw(issue, "updated"))),
    );
    let desc = trim_breaks(&render_adf(field_raw(issue, "description"), true)).to_string();
    let (links, atts, comments) = (valid_objects(field_raw(issue, "issuelinks")), valid_objects(field_raw(issue, "attachment")), valid_objects(field_raw(issue, "comments")));

    let mut out = vec![
        if summary.is_empty() { format!("# {key}") } else { format!("# {key}: {summary}") }, String::new(),
        format!("- Status: {}", if status.is_empty() { "(unknown)" } else { &status }),
        format!("- Assignee: {}", if assignee.is_empty() { "unassigned" } else { &assignee }),
    ];
    if !updated.is_empty() { out.push(format!("- Updated: {updated}")); }
    if !url.is_empty() { out.push(format!("- Link: {}", metadata(url))); }
    if !desc.is_empty() { out.extend([String::new(), "## Description".into(), String::new(), desc]); }
    if !links.is_empty() {
        out.extend([String::new(), format!("## Linked issues ({})", links.len()), String::new()]);
        out.extend(format_issuelinks(issue, "").into_iter().skip(1).filter(|l| !l.is_empty()));
    }
    if !atts.is_empty() {
        out.extend([String::new(), format!("## Attachments ({})", atts.len()), String::new()]);
        out.extend(format_attachments(issue, "").into_iter().skip(1).filter(|l| !l.is_empty()));
    }
    if !comments.is_empty() {
        out.extend([String::new(), format!("## Comments ({})", comments.len()), String::new()]);
        for c in comments.into_iter().take(20) {
            let (author, created) = (metadata(&display_value(c.get("author").unwrap_or(&Value::Null))), metadata(&display_value(c.get("created").unwrap_or(&Value::Null))));
            let bv = c.get("body").or_else(|| c.get("fields").and_then(|f| f.get("body"))).unwrap_or(&Value::Null);
            out.extend([format!("### {author} ({created})"), String::new(), trim_breaks(&render_adf(bv, true)).into(), String::new()]);
        }
    }
    let mut markdown = out.join("\n");
    const MAX_BYTES: usize = 64 * 1024;
    const TRUNCATED: &str = "\n\n[Snapshot truncated]";
    if markdown.len() > MAX_BYTES {
        let mut cutoff = MAX_BYTES - TRUNCATED.len();
        while !markdown.is_char_boundary(cutoff) { cutoff -= 1; }
        markdown.truncate(cutoff);
        markdown.push_str(TRUNCATED);
    }
    markdown
}

fn clip(s: &str, max_len: usize) -> String {
    if s.chars().count() <= max_len || !s.is_ascii() { s.into() } else { format!("{}...", &s[..max_len.saturating_sub(3)]) }
}

pub fn format_picker_row(cols: &[&str], kw: usize, fields: &[&str], labels_csv: &str, color: bool) -> String {
    let (reset, dim, green, yellow, red) = if color { ("\x1b[0m", "\x1b[2m", "\x1b[32m", "\x1b[33m", "\x1b[31m") } else { ("", "", "", "", "") };
    let k = cols.first().copied().unwrap_or("");
    let st_color = |l: &str| if l.starts_with("done") || l.starts_with("closed") || l.starts_with("resolved") { green }
        else if l.contains("progress") || l.contains("review") || l.contains("qa") || l.contains("testing") { yellow }
        else if l.contains("block") || l.contains("hold") { red } else { dim };
    let st_glyph = |l: &str| if !color { "" }
        else if l.starts_with("done") || l.starts_with("closed") || l.starts_with("resolved") { "○ " }
        else if l.contains("progress") || l.contains("review") || l.contains("qa") || l.contains("testing") || l.contains("block") || l.contains("hold") { "● " }
        else { "· " };

    if fields == ["status", "summary"] && !has_explicit_label("status", labels_csv) && !has_explicit_label("summary", labels_csv) {
        let raw_s = cols.get(1).copied().filter(|s| !s.is_empty()).unwrap_or("?");
        let sum = cols.get(2).copied().unwrap_or("");
        let lower = raw_s.to_ascii_lowercase();
        let (c, g) = (st_color(&lower), st_glyph(&lower));
        if !g.is_empty() {
            let s = clip(raw_s, 16);
            return format!("{k}\t{k:<kw$}  {c}{g}{s}{:pad$}{reset}  {sum}{reset}\n", "", pad = 16usize.saturating_sub(s.chars().count()));
        }
        return format!("{k}\t{k:<kw$}  {c}{:<18}{reset}  {sum}{reset}\n", clip(raw_s, 18));
    }
    if fields.is_empty() { return format!("{k}\t{k:<kw$}\n"); }
    let segs: Vec<String> = fields.iter().enumerate().map(|(i, &id)| {
        let raw = cols.get(i + 1).copied().unwrap_or("");
        let mut val = if !raw.is_empty() { raw.to_string() } else if id == "status" { "?".into() } else { "—".into() };
        if id != "summary" { val = clip(&val, 42); }
        let explicit = has_explicit_label(id, labels_csv);
        if id == "status" {
            let c = st_color(&val.to_ascii_lowercase());
            if explicit { format!("{}: {c}{val}{reset}", field_label(id, labels_csv)) } else { format!("{c}{val}{reset}") }
        } else if explicit || !matches!(id, "assignee" | "priority" | "summary") {
            format!("{}: {val}", field_label(id, labels_csv))
        } else { val }
    }).collect();
    format!("{k}\t{k:<kw$}  {}\n", segs.join(" · "))
}
