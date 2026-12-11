mod format;
mod projection;

use format::{format_picker_row, render_issue_lines, render_markdown, wrap_and_style, TextStyle};
use projection::{
    branch_slug, display_value, extract_json_error, field_raw, metadata, metadata_row_from_doc,
    parse_config_file, sanitize_error_line, shell_quote, validate_field_list, validate_key, validate_labels,
};
use serde_json::Value;
use std::path::Path;
use std::{env, fs, process};

fn flag(args: &[String], name: &str) -> Option<String> { args.windows(2).find_map(|w| (w[0] == name).then(|| w[1].clone())) }
fn has_flag(args: &[String], name: &str) -> bool { args.iter().any(|a| a == name) }
fn read_json(path: &str) -> Value {
    let data = fs::read_to_string(path).unwrap_or_else(|e| { eprintln!("could not read {path}: {e}"); process::exit(1); });
    serde_json::from_str(&data).unwrap_or_else(|e| { eprintln!("invalid JSON in {path}: {e}"); process::exit(1); })
}

fn main() {
    let args: Vec<String> = env::args().collect();
    match args.get(1).map(String::as_str) {
        Some("version") => println!("jira-peek-tui {}", env!("CARGO_PKG_VERSION")),
        Some("render") => cmd_render(&args[2..]),
        Some("picker-rows") => cmd_picker_rows(&args[2..]),
        Some("copy-branch") => cmd_copy_branch(&args[2..]),
        Some("copy-markdown") => cmd_copy_markdown(&args[2..]),
        Some("metadata-row") => cmd_metadata_row(&args[2..]),
        Some("config-eval") => cmd_config_eval(&args[2..]),
        Some("error-extract") => cmd_error_extract(&args[2..]),
        Some("normalize-issue") => cmd_normalize_issue(&args[2..]),
        Some("validate-prefs") => cmd_validate_prefs(&args[2..]),
        Some("publish-lock") => {
            let (Some(source), Some(target)) = (args.get(2), args.get(3)) else {
                process::exit(2);
            };
            if fs::rename(source, target).is_err() {
                process::exit(1);
            }
        }
        _ => { eprintln!("usage: jira-peek-tui <render|picker-rows|copy-branch|copy-markdown|metadata-row|config-eval|error-extract|normalize-issue|validate-prefs|publish-lock|version>"); process::exit(2); }
    }
}

fn cmd_render(args: &[String]) {
    let issue = read_json(&flag(args, "--file").unwrap_or_else(|| process::exit(2)));
    let (url, fields_csv, labels_csv) = (flag(args, "--url").unwrap_or_default(), flag(args, "--fields").unwrap_or_default(), flag(args, "--labels").unwrap_or_default());
    let width = flag(args, "--width").and_then(|s| s.parse().ok()).unwrap_or(80);
    let style = match flag(args, "--style").as_deref() { Some("bold") => TextStyle::Bold, Some("plain") => TextStyle::Plain, _ => TextStyle::NoColor };
    let fields: Vec<&str> = fields_csv.split(',').filter(|s| !s.is_empty()).collect();
    let bounded = has_flag(args, "--bounded-preview");
    print!("{}", wrap_and_style(&render_issue_lines(&issue, &url, &fields, &labels_csv), width, bounded, style, &labels_csv));
}

fn cmd_copy_branch(args: &[String]) {
    let key = flag(args, "--key").unwrap_or_default();
    let summary = flag(args, "--file").and_then(|p| fs::read_to_string(p).ok())
        .and_then(|s| serde_json::from_str::<Value>(&s).ok())
        .map(|v| metadata(&display_value(field_raw(&v, "summary")))).unwrap_or_default();
    println!("{}", branch_slug(&key, &summary));
}

fn cmd_copy_markdown(args: &[String]) {
    let issue = read_json(&flag(args, "--file").unwrap_or_else(|| process::exit(2)));
    println!("{}", render_markdown(&issue, &flag(args, "--key").unwrap_or_default(), &flag(args, "--url").unwrap_or_default()));
}

fn cmd_metadata_row(args: &[String]) {
    let doc = read_json(&flag(args, "--file").unwrap_or_else(|| process::exit(2)));
    let key = flag(args, "--key")
        .or_else(|| doc.get("key").and_then(Value::as_str).map(str::to_owned))
        .unwrap_or_else(|| process::exit(2));
    let fields = flag(args, "--fields").unwrap_or_default();
    let backend = flag(args, "--backend").unwrap_or_else(|| "twg".into());
    match metadata_row_from_doc(&doc, &key, &fields, &backend) {
        Some(row) => println!("{row}"),
        None => process::exit(1),
    }
}

fn cmd_config_eval(args: &[String]) {
    let path = flag(args, "--file").unwrap_or_else(|| process::exit(2));
    match parse_config_file(Path::new(&path)) {
        Ok(pairs) => for (k, v) in pairs { println!("{k}={}", shell_quote(&v)); },
        Err(e) => { eprintln!("{e}"); process::exit(1); }
    }
}

fn cmd_error_extract(args: &[String]) {
    let path = flag(args, "--file").unwrap_or_else(|| process::exit(2));
    let Ok(raw) = fs::read_to_string(&path) else { process::exit(1); };
    let candidate = if has_flag(args, "--json") {
        match serde_json::from_str::<Value>(&raw).ok().and_then(|v| extract_json_error(&v)) { Some(m) => m, None => process::exit(1) }
    } else { raw };
    match sanitize_error_line(&candidate) { Some(s) => print!("{s}"), None => process::exit(1) }
}

fn cmd_normalize_issue(args: &[String]) {
    let doc = read_json(&flag(args, "--file").unwrap_or_else(|| process::exit(2)));
    let key = flag(args, "--key").unwrap_or_else(|| process::exit(2));
    let req = flag(args, "--request").unwrap_or_default();
    let Some(obj) = doc.as_object() else { process::exit(1); };
    let issue = match obj.get("data") {
        Some(Value::Array(a)) if a.len() == 1 => &a[0],
        Some(Value::Array(_)) => process::exit(1),
        Some(Value::Object(_)) => &doc["data"],
        _ => &doc,
    };
    let Some(imap) = issue.as_object() else { process::exit(1); };
    if imap.get("key").and_then(Value::as_str) != Some(key.as_str()) { process::exit(1); }
    let mut merged = imap.get("fields").and_then(Value::as_object).cloned().unwrap_or_default();
    for (k, v) in imap { merged.insert(k.clone(), v.clone()); }
    merged.insert("_peek_request".into(), Value::String(req));
    println!("{}", Value::Object(merged));
}

fn cmd_validate_prefs(args: &[String]) {
    let ok = match args.first().map(String::as_str) {
        Some("fields") => validate_field_list(args.get(1).map(String::as_str).unwrap_or(""), args.get(2).map(String::as_str).unwrap_or("")),
        Some("labels") => validate_labels(args.get(1).map(String::as_str).unwrap_or("")),
        _ => false,
    };
    if !ok { process::exit(1); }
}

fn cmd_picker_rows(args: &[String]) {
    let cand_path = flag(args, "--candidates").unwrap_or_else(|| process::exit(2));
    let rows_dir = flag(args, "--rows-dir").unwrap_or_else(|| process::exit(2));
    let failed_dir = flag(args, "--failed-dir").unwrap_or_else(|| process::exit(2));
    let max_c: usize = flag(args, "--max-candidates").and_then(|s| s.parse().ok()).unwrap_or(50);
    let (fields_csv, labels_csv, color) = (flag(args, "--fields").unwrap_or_default(), flag(args, "--labels").unwrap_or_default(), has_flag(args, "--color"));
    let fields: Vec<&str> = fields_csv.split(',').filter(|s| !s.is_empty()).collect();
    let keys: Vec<String> = fs::read_to_string(&cand_path).unwrap_or_default().lines().filter(|k| validate_key(k)).map(str::to_string).collect();
    let kw = keys.iter().map(String::len).max().unwrap_or(7).max(7);
    let (dim, reset) = if color { ("\x1b[2m", "\x1b[0m") } else { ("", "") };
    let mut out = String::with_capacity(keys.len() * 96);
    for (idx, key) in keys.iter().enumerate() {
        let row_path = Path::new(&rows_dir).join(key);
        let row_data = fs::read_to_string(&row_path).ok().filter(|s| !s.is_empty());
        if let Some(data) = row_data {
            if Path::new(&failed_dir).join(key).exists() {
                out.push_str(&format!("{key}\t{key:<kw$}  {dim}{:<18}{reset}  (could not load)\n", "?"));
            } else if let Some(first) = data.lines().next() {
                let cols: Vec<&str> = first.split('\t').collect();
                out.push_str(&format_picker_row(&cols, kw, &fields, &labels_csv, color));
            }
        } else {
            let ph = if idx < max_c { "fetching..." } else { "preview on select" };
            out.push_str(&format!("{key}\t{key:<kw$}  {dim}{ph}{reset}\n"));
        }
    }
    print!("{out}");
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn branch_slug_cuts_at_word_boundary_within_60_chars() {
        let s = branch_slug("DEMO-1042", "Upgrade Herdr TUI plugin with native Rust rendering and popup layout support");
        assert!(s.len() <= 60 && s.starts_with("demo-1042-upgrade-herdr-tui") && !s.ends_with('-'));
        assert_eq!(branch_slug("ABC-1", ""), "abc-1");
    }

    #[test]
    fn validate_key_rejects_traversal_and_lowercase() {
        assert!(validate_key("DEMO-1042") && validate_key("OPS_2-9"));
        assert!(!validate_key("../ETC-1") && !validate_key("demo-1") && !validate_key("DEMO-"));
    }

    #[test]
    fn wrapping_preserves_heading_indents_and_inner_spacing() {
        let heading = vec!["## Alpha beta gamma delta".to_string()];
        let code = vec!["a\tb  cc next word".to_string()];
        assert_eq!(
            wrap_and_style(&heading, 20, true, TextStyle::NoColor, ""),
            "## Alpha beta gamma\n   delta\n"
        );
        assert_eq!(
            wrap_and_style(&code, 15, true, TextStyle::NoColor, ""),
            "a\tb  cc\nnext word\n"
        );
    }

    #[test]
    fn ordered_list_numbering_can_continue_past_i64_max() {
        let list = json!({
            "type": "orderedList",
            "attrs": {"order": i64::MAX},
            "content": [
                {"type": "listItem", "content": [{"type": "text", "text": "First"}]},
                {"type": "listItem", "content": [{"type": "text", "text": "Second"}]}
            ]
        });
        assert_eq!(
            projection::render_adf(&list, false),
            "9223372036854775807. First\n9223372036854775808. Second\n\n"
        );
    }

    #[test]
    fn render_and_style_dims_metadata_and_bolds_headings() {
        let issue = json!({
            "key": "DEMO-42",
            "fields": {
                "summary": "Verify TUI rendering", "status": {"name": "In Progress"}, "assignee": {"displayName": "Alex"},
                "updated": "2026-04-17T10:30:00.000+0000", "description": "Line one.",
                "comments": [{"author": {"displayName": "Sam"}, "created": "2026-04-17T11:00:00.000+0000", "body": "Looks good"}],
                "issuelinks": [{"type": {"outward": "blocks"}, "outwardIssue": {"key": "DEMO-99", "fields": {"summary": "Release", "status": {"name": "To Do"}}}}],
                "attachment": [{"filename": "trace.log", "size": 2048}]
            }
        });
        let lines = render_issue_lines(&issue, "https://jira.example.test/browse/DEMO-42", &["status", "assignee", "updated", "description", "issuelinks", "attachment", "comments"], "");
        let styled = wrap_and_style(&lines, 80, false, TextStyle::Bold, "");
        assert!(styled.contains("\x1b[1mDEMO-42\x1b[0m") && styled.contains("blocks DEMO-99: Release [To Do]") && styled.contains("trace.log (2 KB)") && styled.contains("\x1b[2mSam  17 Apr 2026, 11:00 +00:00\x1b[0m"));
        assert!(!wrap_and_style(&lines, 80, false, TextStyle::NoColor, "").contains('\x1b'));
    }

    #[test]
    fn picker_row_applies_glyphs_only_in_color_mode() {
        let colored = format_picker_row(&["DEMO-1", "Done", "Ship feature"], 8, &["status", "summary"], "", true);
        let plain = format_picker_row(&["DEMO-1", "Done", "Ship feature"], 8, &["status", "summary"], "", false);
        assert!(colored.contains("○ Done") && !plain.contains("○") && !plain.contains('\x1b'));
    }

    #[test]
    fn markdown_and_metadata_and_error_extract_work() {
        let issue = json!({"key": "DEMO-7", "fields": {"summary": "Fix cache", "status": {"name": "Done"}, "assignee": {"displayName": "Alex"}, "issuelinks": [{"type": {"inward": "is blocked by"}, "inwardIssue": {"key": "DEMO-3", "fields": {"summary": "Prep", "status": {"name": "Done"}}}}], "attachment": [{"filename": "spec.pdf", "size": 1_572_864}]}});
        let md = render_markdown(&issue, "DEMO-7", "https://jira.example.test/browse/DEMO-7");
        assert!(md.contains("# DEMO-7: Fix cache") && md.contains("## Linked issues (1)") && md.contains("spec.pdf (1.5 MB)"));
        assert_eq!(metadata_row_from_doc(&issue, "DEMO-7", "status,summary", "twg").as_deref(), Some("DEMO-7\tDone\tFix cache"));
        assert_eq!(sanitize_error_line("curl failed for https://jira.example.test/api").as_deref(), Some("curl failed for [url]"));
        assert_eq!(sanitize_error_line("Authorization: Bearer secret123"), None);
    }
}
