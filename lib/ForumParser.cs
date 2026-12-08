using System;
using System.Collections.Generic;
using System.Net;
using System.Text;
using System.Text.RegularExpressions;

public static class ForumParser {
    public static string Clean(string text) {
        text = WebUtility.HtmlDecode(text).Replace('\u00a0', ' ').Replace('\u202f', ' ').Replace('\u2009', ' ').Replace('\u2014', '-').Replace('\u2013', '-');
        text = Regex.Replace(text, @"(?m)^-[ \t]*(?:\r?\n[ \t]*)+", "- ");
        text = Regex.Replace(text, "[ \\t]+", " ");
        text = Regex.Replace(text, " *\\r?\\n *", "\n");
        return Regex.Replace(text, "\\n{3,}", "\n\n").Trim();
    }
    public static string Attribute(string tag, string name) {
        var match = Regex.Match(tag, "\\b" + name + "\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)'|([^\\s>]+))", RegexOptions.IgnoreCase);
        return WebUtility.HtmlDecode(match.Groups[1].Success ? match.Groups[1].Value : match.Groups[2].Success ? match.Groups[2].Value : match.Groups[3].Value);
    }
    public static string Parse(string html, string pageUrl) {
        html = Regex.Replace(html, @"<!--.*?-->|<(script|style|noscript)\b[^>]*>.*?</\1\s*>", "", RegexOptions.Singleline | RegexOptions.IgnoreCase);
        int depth = 0, capture = -1, posts = 0;
        string post = "";
        var output = new StringBuilder();
        var body = new StringBuilder();
        var links = new HashSet<string>();
        foreach (Match token in Regex.Matches(html, @"<[^>]+>|[^<]+", RegexOptions.Singleline)) {
            string value = token.Value;
            if (!value.StartsWith("<")) {
                if (capture >= 0) body.Append(value);
                continue;
            }
            var tagMatch = Regex.Match(value, @"^<\s*(/?)\s*([a-z0-9]+)", RegexOptions.IgnoreCase);
            if (!tagMatch.Success) continue;
            bool closing = tagMatch.Groups[1].Value == "/";
            string tag = tagMatch.Groups[2].Value.ToLowerInvariant();
            if (tag == "article") post = closing ? "" : Attribute(value, "data-content");
            if (tag == "div") {
                if (!closing) {
                    depth++;
                    if (capture < 0 && post.StartsWith("post-") && Regex.IsMatch(Attribute(value, "class"), @"(^|\s)bbWrapper(\s|$)")) {
                        capture = depth;
                        body.Clear();
                        links.Clear();
                    }
                } else {
                    if (capture == depth) {
                        string text = Clean(body.ToString());
                        if (text.Length > 0) {
                            posts++;
                            output.Append("[Сообщение ").Append(post == "" ? posts.ToString() : post).Append("]\n\n").Append(text).Append("\n\n");
                        }
                        capture = -1;
                    }
                    depth--;
                    if (depth < 0) throw new FormatException("Некорректная структура страницы форума.");
                }
            }
            if (capture < 0) continue;
            if (tag == "li" && !closing) body.Append("\n- ");
            else if (tag == "br" || tag == "p" || tag == "div" || Regex.IsMatch(tag, "^h[1-6]$") || tag == "tr") body.Append('\n');
            if (tag == "td" && closing) body.Append(" | ");
            if ((tag == "img" || tag == "a") && !closing) {
                string address = Attribute(value, tag == "img" ? "src" : "href");
                Uri uri;
                if (address != "" && Uri.TryCreate(new Uri(pageUrl), address, out uri) && uri.Scheme == "https" && links.Add(uri.AbsoluteUri))
                    body.Append(tag == "img" ? "\n[Изображение] " : " ").Append(uri.AbsoluteUri).Append(tag == "img" ? "\n" : " ");
            }
        }
        if (capture >= 0 || posts == 0) throw new FormatException("Форум не вернул тексты правил. Сохранённая копия не изменена.");
        return Clean(output.ToString());
    }
    public static string ParseMirror(string html) {
        var result = new StringBuilder();
        foreach (Match section in Regex.Matches(html, @"<section\b[^>]*id=""rule-[^""]+""[^>]*>(.*?)</section>", RegexOptions.Singleline | RegexOptions.IgnoreCase)) {
            string markup = Regex.Replace(section.Groups[1].Value, @"<li\b[^>]*>", "\n- ", RegexOptions.IgnoreCase);
            markup = Regex.Replace(markup, @"<h[1-6]\b[^>]*>(?!\s*\d+(?:\.\d+)+(?:\s|[<.:]|$))", "\n## ", RegexOptions.IgnoreCase);
            string value = Regex.Replace(markup, @"</?(?:p|div|li|br|h[1-6])\b[^>]*>", "\n", RegexOptions.IgnoreCase);
            value = Regex.Replace(value, "<[^>]+>", "");
            result.Append(Clean(value)).Append("\n\n");
        }
        if (result.Length < 100) throw new FormatException("Копия правил не содержит пунктов.");
        return Clean(result.ToString());
    }
    public static string Next(string html, string pageUrl, string topicId) {
        foreach (Match match in Regex.Matches(html, @"<a\b[^>]*>", RegexOptions.IgnoreCase)) {
            string rel = Attribute(match.Value, "rel"), classes = Attribute(match.Value, "class");
            if (!Regex.IsMatch(rel, @"(^|\s)next(\s|$)") && !classes.Contains("pageNav-jump--next")) continue;
            Uri uri;
            if (Uri.TryCreate(new Uri(pageUrl), Attribute(match.Value, "href"), out uri) && uri.Scheme == "https" && uri.Host == "forum.majestic-rp.ru" && Regex.IsMatch(uri.AbsolutePath, @"^/threads/[^/]*\." + topicId + @"/(page-\d+)?/?$")) return uri.AbsoluteUri;
            throw new FormatException("Некорректная ссылка следующей страницы.");
        }
        return "";
    }
}
