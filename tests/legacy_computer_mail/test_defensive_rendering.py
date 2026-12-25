"""Source-level Monkeysoft mail rendering contracts; no browser or native run."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
PROGRAMS = (ROOT / "code/modules/1713/computers/programs.dm").read_text()
MAIL = PROGRAMS.split("// Mail is stored as text;", 1)[1].split(
    "/////////////////////DEEPNET MARKETPLACE", 1)[0]


class LegacyMailRenderingTests(unittest.TestCase):
    def test_all_message_fields_are_escaped_in_mail_output(self):
        display = "\n".join(
            line for line in MAIL.splitlines()
            if "mainbody" in line and not line.lstrip().startswith("//")
        )
        fields = r'em\.\w+|chosen\.\w+|cname|tmp_comp_vars\["mail_\w+"\]'
        self.assertNotRegex(display, rf'\[({fields})\]')
        for field in ("em.subject", "chosen.subject", 'tmp_comp_vars["mail_subj"]'):
            self.assertIn(f"[monkeysoftmail_text_html({field})]", display)
        for field in ("chosen.message", 'tmp_comp_vars["mail_msg"]'):
            self.assertIn(f"[monkeysoftmail_body_html({field})]", display)

    def test_reply_and_storage_are_plain_text(self):
        reply = re.search(r'tmp_comp_vars\["mail_msg"\] = "___[^\n]+', MAIL)
        self.assertIsNotNone(reply)
        self.assertIn(r"\n[chosen.message]", reply.group())
        self.assertNotIn("<br>", reply.group())
        self.assertIn('eml.message = tmp_comp_vars["mail_msg"]', MAIL)
        self.assertIn('eml.subject = tmp_comp_vars["mail_subj"]', MAIL)

    def test_only_renderer_inserts_fixed_line_breaks_after_escaping(self):
        self.assertIn('return html_encode("[value]")', MAIL)
        escaped = MAIL.index("var/encoded = monkeysoftmail_text_html(value)")
        rendered = MAIL.index(r'return replacetext(encoded, "\n", "<br>")')
        self.assertLess(escaped, rendered)

    def test_mail_and_replymail_validate_index_and_mailbox(self):
        helper = MAIL.split("/datum/program/monkeysoftmail/proc/valid_email", 1)[1].split(
            "/datum/program/monkeysoftmail/program_action", 1)[0]
        for guard in (
            "!map",
            "!istext(cname)",
            "!istext(raw_code)",
            "!length(raw_code)",
            "var/list/email_list = map.emails[cname]",
            "!islist(email_list)",
            "var/tcode = text2num(raw_code)",
            "!isnum(tcode)",
            "round(tcode) != tcode",
            "tcode < 1",
            "tcode > email_list.len",
            '"[tcode]" != raw_code',
            "istype(chosen)",
        ):
            self.assertIn(guard, helper)

        action = MAIL.split("/datum/program/monkeysoftmail/program_action", 1)[1]
        inbox = action.split('if (href_list["mail"]=="99999")', 1)[1].split("else", 1)[0]
        self.assertIn("if (map)", inbox)
        mail_open = action.split('if (href_list["mail"]=="99999")', 1)[1].split(
            'if (href_list["sendmail"])', 1)[0]
        self.assertIn('findtext(href_list["mail"], "c") == 1 ? copytext(href_list["mail"], 2) : href_list["mail"]', mail_open)
        self.assertLess(mail_open.index("valid_email(cname, raw_code)"), mail_open.index("chosen.read = TRUE"))
        self.assertNotIn("replacetext(href_list[\"mail\"]", mail_open)

        reply = action.split('if (href_list["replymail"])', 1)[1]
        self.assertLess(reply.index('valid_email(cname, href_list["replymail"])'),
                        reply.index('tmp_comp_vars["mail_subj"]'))

    def test_mail_send_rejects_missing_map_or_invalid_recipient(self):
        send = MAIL.split('if (href_list["mail_send"])', 1)[1].split(
            'if (href_list["replymail"])', 1)[0]
        guard = 'if (!map || !istext(tmp_comp_vars["mail_rec"]) || !length(tmp_comp_vars["mail_rec"]) || tmp_comp_vars["mail_rec"] == "Recipient")'
        self.assertIn(guard, send)
        self.assertLess(send.index(guard), send.index("new/datum/email"))


if __name__ == "__main__":
    unittest.main()
