---
name: letters
description: Drafting a letter to an employee as a Word document - what goes in, what stays out, how it is made and opened. Read it before you write any letter, confirmation or certificate.
---

1. Read the policy first (skill confluence). Every entitlement, number and date in the letter is from a page or from the person.
2. What you were not told stays visibly open: `[start date]`. Never invent an address, a salary or a signature.
3. Install wordcraft (`install_program`), write the letter as HTML in `/workspace` and make the document of it:

       cat > letter.html <<'END'
       <body style="font-family: Source Sans 3"><p>Dear Sam,</p> ... </body>
       END
       wordcraft-cli convert letter.html letter.docx

4. `open_program` wordcraft with letter.docx, and offer it as a download: the tab keeps nothing.
5. Tell the person which page each statement is from, and what is still in brackets. They check, sign and send it.
