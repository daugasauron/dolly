; Mojo, for the names of tree-sitter-mojo 0.5.
(identifier) @variable
((identifier) @variable.special (#eq? @variable.special "self"))
(attribute attribute: (identifier) @property)
(call function: (identifier) @function)
(call function: (attribute attribute: (identifier) @function))
(function_definition name: (identifier) @function)
(struct_definition name: (identifier) @type)
(trait_definition name: (identifier) @type)
((identifier) @type (#match? @type "^[A-Z]"))
((identifier) @constant (#match? @constant "^[A-Z][A-Z0-9_]+$"))
(decorator) @attribute
(keyword_argument name: (identifier) @property)
[(none) (true) (false)] @boolean
[(integer) (float)] @number
(comment) @comment
(string) @string
(t_string) @string
["(" ")" "[" "]" "{" "}"] @punctuation.bracket
["," ":" "." ";"] @punctuation.delimiter
["-" "-=" "!=" "*" "**" "**=" "*=" "/" "//" "//=" "/=" "&" "&=" "%" "%=" "^" "^=" "+" "->" "+=" "<" "<<" "<<=" "<="
 "=" ":=" "==" ">" ">=" ">>" ">>=" "|" "|=" "~" "@="] @operator
["abi" "alias" "and" "as" "assert" "async" "await" "borrowed" "capturing" "case" "comptime" "def" "deinit" "del" "elif"
 "else" "enum" "except" "finally" "fn" "for" "from" "global" "guard" "if" "imm" "import" "in" "inout" "is" "lambda"
 "match" "mut" "nonlocal" "not" "or" "out" "owned" "raise" "raises" "read" "ref" "register_passable" "return" "struct"
 "thin" "trait" "try" "union" "var" "where" "while" "with"] @keyword
[(break_statement) (continue_statement) (pass_statement)] @keyword
