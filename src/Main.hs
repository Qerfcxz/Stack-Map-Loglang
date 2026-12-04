{-# LANGUAGE DuplicateRecordFields #-}
{-# LANGUAGE OverloadedRecordDot #-}

module Main where

import Control.Exception (IOException, catch)
import Control.Monad (foldM, replicateM, unless)
import Data.Char (isDigit, isSpace)
import Data.List (intercalate, isPrefixOf, sortBy)
import qualified Data.Map.Strict as Map
import Data.Map.Strict (Map)
import Data.Ord (comparing)
import System.IO (BufferMode(NoBuffering), hSetBuffering, stdout)
import Text.ParserCombinators.ReadP
    ( ReadP
    , char
    , eof
    , get
    , munch1
    , readP_to_S
    , sepBy
    , skipSpaces
    , (<++)
    )
import Text.Read (readMaybe)

data Token
    = TSym String
    | TLam String Token
    | TList [Token]
    | TOp String
    | TStackId String
    | TMapId String
    | TPerm [Int]
    | TMacroParam String
    | TMacroSpliceParam String
    deriving (Eq)

data MacroDef = MacroDef
    { macro_params :: [String]
    , macro_body   :: Token
    }

type MacroEnv = [(String, MacroDef)]

data DisplayMode = ConcatMode | RawMode
    deriving (Eq)

data State = State
    { input_stack  :: [Token]
    , num_stack    :: [Token]
    , quant_stack  :: [Token]
    , wait_stack   :: [Token]
    , output_stack :: [Token]
    , smap         :: Map String Token
    , amap         :: Map String Token
    , imap         :: Map String Token
    , omap         :: Map String Token
    , qmap         :: Map String Token
    , emap         :: Map String Token
    }

free_vars :: Token -> [String]
free_vars tok = case tok of
    TSym s   -> [s]
    TLam v b -> filter (/= v) (free_vars b)
    TList ts -> concatMap free_vars ts
    _        -> []

all_syms :: Token -> [String]
all_syms tok = case tok of
    TSym s   -> [s]
    TLam v b -> v : all_syms b
    TList ts -> concatMap all_syms ts
    _        -> []

fresh_var :: [String] -> String
fresh_var used = head [v | i <- [(0 :: Int)..], let v = "_v" ++ show i, v `notElem` used]

subst_var :: String -> Token -> Token -> Token
subst_var var val token = case token of
    TSym s -> if s == var then val else TSym s
    TLam v b
        | v == var -> TLam v b
        | v `elem` free_vars val ->
            let used = var : free_vars val ++ all_syms b
                v'   = fresh_var used
                b'   = subst_var v (TSym v') b
            in TLam v' (subst_var var val b')
        | otherwise -> TLam v (subst_var var val b)
    TList ts -> TList (map (subst_var var val) ts)
    _        -> token

alpha_eq :: Token -> Token -> Bool
alpha_eq (TLam v1 b1) (TLam v2 b2)
    | v1 == v2  = alpha_eq b1 b2
    | otherwise =
        let vf = fresh_var (free_vars b1 ++ free_vars b2 ++ all_syms b1 ++ all_syms b2)
        in alpha_eq (subst_var v1 (TSym vf) b1) (subst_var v2 (TSym vf) b2)
alpha_eq (TList xs) (TList ys) =
    length xs == length ys && all (uncurry alpha_eq) (zip xs ys)
alpha_eq a b = a == b

permute_tokens :: [Int] -> [Token] -> Maybe [Token]
permute_tokens idxs stk =
    let n = length idxs
    in if length stk >= n && all (\i -> i >= 1 && i <= n) idxs
        then
            let (top_n, rest) = splitAt n stk
                permuted = map (\i -> top_n !! (i - 1)) idxs
            in Just (permuted ++ rest)
        else Nothing

get_map :: String -> State -> Maybe (Map String Token)
get_map "SM" s = Just s.smap
get_map "AM" s = Just s.amap
get_map "IM" s = Just s.imap
get_map "OM" s = Just s.omap
get_map "QM" s = Just s.qmap
get_map "EM" s = Just s.emap
get_map _    _ = Nothing

set_map :: String -> Map String Token -> State -> State
set_map "SM" m s = s { smap = m }
set_map "AM" m s = s { amap = m }
set_map "IM" m s = s { imap = m }
set_map "OM" m s = s { omap = m }
set_map "QM" m s = s { qmap = m }
set_map "EM" m s = s { emap = m }
set_map _    _ s = s

get_stack :: String -> State -> Maybe [Token]
get_stack "IS" s = Just s.input_stack
get_stack "NS" s = Just s.num_stack
get_stack "QS" s = Just s.quant_stack
get_stack "WS" s = Just s.wait_stack
get_stack "OS" s = Just s.output_stack
get_stack _    _ = Nothing

set_stack :: String -> [Token] -> State -> State
set_stack "IS" stk s = s { input_stack  = stk }
set_stack "NS" stk s = s { num_stack    = stk }
set_stack "QS" stk s = s { quant_stack  = stk }
set_stack "WS" stk s = s { wait_stack   = stk }
set_stack "OS" stk s = s { output_stack = stk }
set_stack _    _   s = s

start_rule :: State -> Maybe State
start_rule state = case state.input_stack of
    [] -> Nothing
    TList [] : is_rest ->
        Just state { input_stack = is_rest }
    TList (t : ts) : is_rest ->
        Just state { input_stack = TList ts : is_rest, output_stack = t : state.output_stack }
    t : is_rest ->
        Just state { input_stack = is_rest, output_stack = t : state.output_stack }

loop_rule :: State -> Maybe State
loop_rule state = case state.output_stack of

    ( TOp "!" : TOp "SPLICE" : TSym a : TSym b : os_rest ) ->
        Just state { output_stack = TSym (a ++ b) : os_rest }
    ( TOp "!" : TOp "SPLICE" : TList a : TList b : os_rest ) ->
        Just state { output_stack = TList (a ++ b) : os_rest }

    ( TOp "!" : TOp "APPLY" : TLam var body : b : os_rest ) ->
        Just state { output_stack = subst_var var b body : os_rest }

    ( TOp "!" : TOp "ABSTRACT" : TSym a : body : os_rest ) ->
        Just state { output_stack = TLam a body : os_rest }

    ( TOp "!" : TOp "ELIMINATE" : a : b : os_rest ) ->
        if alpha_eq a b
            then Just state { output_stack = os_rest }
            else Just state { output_stack = a : b : os_rest }

    ( TOp "!" : TOp "INSERT" : TMapId m_id : TSym key : val : os_rest )
        | Just m <- get_map m_id state ->
            Just (set_map m_id (Map.insert key val m) state { output_stack = os_rest })

    ( TOp "!" : TOp "DELETE" : TMapId m_id : TSym key : os_rest )
        | Just m <- get_map m_id state ->
            Just (set_map m_id (Map.delete key m) state { output_stack = os_rest })

    ( TOp "!" : TOp "LOOKUP" : TMapId m_id : TSym key : os_rest )
        | Just m   <- get_map m_id state
        , Just val <- Map.lookup key m ->
            Just state { output_stack = val : os_rest }

    ( TOp "!" : TOp "BACK" : TStackId s_id : a : os_rest )
        | s_id == "OS" ->
            Just state { output_stack = a : os_rest }
        | Just stk <- get_stack s_id state ->
            Just (set_stack s_id (a : stk) state { output_stack = os_rest })

    ( TOp "!" : TOp "GET" : TStackId s_id : os_rest )
        | s_id == "OS"
        , _ : _ <- os_rest ->
            Just state { output_stack = os_rest }
        | s_id /= "OS"
        , Just (x : xs) <- get_stack s_id state ->
            Just (set_stack s_id xs state { output_stack = x : os_rest })

    ( TOp "!" : TOp "PERMUTE" : TStackId s_id : TPerm idxs : os_rest )
        | s_id == "OS"
        , Just new_os <- permute_tokens idxs os_rest ->
            Just state { output_stack = new_os }
        | s_id /= "OS"
        , Just stk <- get_stack s_id state
        , Just new_stk <- permute_tokens idxs stk ->
            Just (set_stack s_id new_stk state { output_stack = os_rest })

    ( TOp "!" : TOp "SWAP" : TPerm idxs : os_rest ) ->
        let swapped = case idxs of
                []       -> []
                [x]      -> [x]
                (x : xs) -> last xs : init xs ++ [x]
        in Just state { output_stack = TPerm swapped : os_rest }

    ( TOp "!" : TOp "LEFT" : TPerm idxs : os_rest ) ->
        let rotated = case idxs of
                []       -> []
                (x : xs) -> xs ++ [x]
        in Just state { output_stack = TPerm rotated : os_rest }

    ( TOp "!" : TOp "RIGHT" : TPerm idxs : os_rest ) ->
        let rotated = case idxs of
                [] -> []
                xs -> last xs : init xs
        in Just state { output_stack = TPerm rotated : os_rest }

    ( TOp "!" : TOp "TOP" : TPerm idxs : os_rest ) ->
        Just state { output_stack = TPerm (idxs ++ [length idxs + 1]) : os_rest }

    ( TOp "!" : TOp "BOTTOM" : TPerm idxs : os_rest ) ->
        Just state { output_stack = TPerm (1 : map (+ 1) idxs) : os_rest }

    ( TOp "!" : os_rest ) ->
        Just state { output_stack = TSym "?" : os_rest }

    _ -> Nothing

subst_macro_params :: [(String, Token)] -> Token -> Token
subst_macro_params pmap tok = case tok of
    TMacroParam p -> case lookup p pmap of
        Just arg -> arg
        Nothing  -> tok
    TLam v b -> TLam v (subst_macro_params pmap b)
    TList ts -> TList (concatMap expand_elem ts)
    _        -> tok
  where
    expand_elem (TMacroSpliceParam p) = case lookup p pmap of
        Just (TList xs) -> xs
        Just other      -> [other]
        Nothing         -> [TMacroSpliceParam p]
    expand_elem t = [subst_macro_params pmap t]

is_delim :: Char -> Bool
is_delim c = isSpace c || c `elem` "[],()\""

quoted_str_p :: ReadP String
quoted_str_p = char '"' *> go <* char '"'
  where
    go = do
        c <- get
        case c of
            '"'  -> fail "end of string"
            '\\' -> do
                esc <- get
                rest <- go <++ return ""
                return (esc : rest)
            _    -> do
                rest <- go <++ return ""
                return (c : rest)
      <++ return ""

quoted_p :: ReadP Token
quoted_p = TSym <$> quoted_str_p

perm_p :: ReadP Token
perm_p = do
    _ <- char '('
    skipSpaces
    nums <- sepBy (munch1 isDigit) (skipSpaces *> char ',' <* skipSpaces)
    skipSpaces
    _ <- char ')'
    return (TPerm (map read nums))

paren_elems_p :: MacroEnv -> [String] -> [String] -> ReadP [Token]
paren_elems_p env params bound = do
    _ <- char '('
    skipSpaces
    ts <- loop
    _ <- char ')'
    return ts
  where
    loop = do
        skipSpaces
        is_close <- (char ')' >> fail "close") <++ return False
        if is_close
            then return []
            else do
                t <- tokens_parser env params bound
                skipSpaces
                rest <- loop <++ return []
                return (t ++ rest)
      <++ return []

list_p :: MacroEnv -> [String] -> [String] -> ReadP Token
list_p env params bound = do
    _ <- char '['
    ts <- list_elems_p env params bound
    _ <- char ']'
    return (TList ts)

list_elems_p :: MacroEnv -> [String] -> [String] -> ReadP [Token]
list_elems_p env params bound = do
    skipSpaces
    is_end <- (look_close >> return True) <++ return False
    if is_end
        then return []
        else go
  where
    look_close = do
        c <- get
        if c == ']' then fail "restore" else fail "not close"
    go = do
        ts <- tokens_parser env params bound
        skipSpaces
        has_comma <- (char ',' >> return True) <++ return False
        if has_comma
            then do
                skipSpaces
                rest <- (go <++ return [])
                return (ts ++ rest)
            else do
                rest <- (go <++ return [])
                return (ts ++ rest)

list_p_clean :: MacroEnv -> [String] -> [String] -> ReadP Token
list_p_clean env params bound = do
    _ <- char '['
    skipSpaces
    ts <- elems_loop
    skipSpaces
    _ <- char ']'
    return (TList ts)
  where
    elems_loop =
        (do
            ts <- tokens_parser env params bound
            skipSpaces
            has_comma <- (char ',' >> return True) <++ return False
            if has_comma
                then do
                    skipSpaces
                    rest <- elems_loop <++ return []
                    return (ts ++ rest)
                else do
                    rest <- elems_loop <++ return []
                    return (ts ++ rest)
        ) <++ return []

lambda_p :: MacroEnv -> [String] -> [String] -> ReadP Token
lambda_p env params bound = do
    _ <- char 'λ' <++ char '\\'
    skipSpaces
    v <- quoted_str_p <++ munch1 (\c -> not (isSpace c || c `elem` ".[],()\""))
    skipSpaces
    _ <- char '.'
    skipSpaces
    body <- single_token_parser env params (v : bound)
    return (TLam v body)

classify_atom :: String -> Token
classify_atom s
    | s `elem` [ "!", "SPLICE", "APPLY", "ABSTRACT", "ELIMINATE"
               , "INSERT", "DELETE", "LOOKUP", "BACK", "GET"
               , "PERMUTE", "SWAP", "LEFT", "RIGHT", "TOP", "BOTTOM"
               ] = TOp s
    | s `elem` [ "IS", "NS", "QS", "WS", "OS" ] = TStackId s
    | s `elem` [ "SM", "AM", "IM", "OM", "QM", "EM" ] = TMapId s
    | otherwise = TSym s

atom_or_macro_p :: MacroEnv -> [String] -> [String] -> ReadP Token
atom_or_macro_p env params bound = do
    s <- munch1 (not . is_delim)
    case s of
        ('@' : pname) | pname `elem` params ->
            return (TMacroParam pname)
        _ | s `elem` bound ->
            return (TSym s)
        _ -> case lookup s env of
            Just (MacroDef mparams mbody) -> do
                args <- replicateM (length mparams) (single_token_parser env params bound)
                return (subst_macro_params (zip mparams args) mbody)
            Nothing ->
                return (classify_atom s)

hash_tokens_p :: MacroEnv -> [String] -> [String] -> ReadP [Token]
hash_tokens_p env params bound = do
    _ <- char '#'
    (do
        ts <- paren_elems_p env params bound
        case ts of
            [TList inner] -> return inner
            _             -> fail "Expected a single list inside #(...)"
     ) <++ (do
        s <- munch1 (not . is_delim)
        case s of
            ('@' : pname) | pname `elem` params ->
                return [TMacroSpliceParam pname]
            _ -> case lookup s env of
                Just (MacroDef mparams mbody) -> do
                    args <- replicateM (length mparams) (single_token_parser env params bound)
                    case subst_macro_params (zip mparams args) mbody of
                        TList inner -> return inner
                        other       -> return [other]
                Nothing ->
                    fail ("Unknown macro after #: " ++ s)
     )

single_token_parser :: MacroEnv -> [String] -> [String] -> ReadP Token
single_token_parser env params bound = skipSpaces *>
    (   quoted_p
    <++ perm_p
    <++ (do
            ts <- paren_elems_p env params bound
            case ts of
                [t] -> return t
                _   -> fail "Expected single token in parentheses"
        )
    <++ list_p_clean env params bound
    <++ lambda_p env params bound
    <++ atom_or_macro_p env params bound
    )

tokens_parser :: MacroEnv -> [String] -> [String] -> ReadP [Token]
tokens_parser env params bound = skipSpaces *>
    (   ((:[]) <$> quoted_p)
    <++ ((:[]) <$> perm_p)
    <++ paren_elems_p env params bound
    <++ ((:[]) <$> list_p_clean env params bound)
    <++ ((:[]) <$> lambda_p env params bound)
    <++ hash_tokens_p env params bound
    <++ ((:[]) <$> atom_or_macro_p env params bound)
    )

top_elems_p :: MacroEnv -> [String] -> ReadP [Token]
top_elems_p env params = do
    skipSpaces
    is_end <- (eof >> return True) <++ return False
    if is_end
        then return []
        else do
            ts <- tokens_parser env params []
            rest <- top_elems_p env params
            return (ts ++ rest)

parse_tokens :: MacroEnv -> [String] -> String -> Maybe [Token]
parse_tokens env params str =
    case readP_to_S (top_elems_p env params <* skipSpaces <* eof) str of
        ((tokens, _) : _) -> Just tokens
        _                 -> Nothing

split_define_sep :: String -> Maybe (String, String)
split_define_sep = go ""
  where
    go _ [] = Nothing
    go acc (':' : '=' : rest) =
        let lhs = reverse acc
        in if any (`elem` "\"[]()") lhs
            then Nothing
            else Just (lhs, rest)
    go acc (c : cs) = go (c : acc) cs

parse_define_cmd :: String -> Maybe (String, [String], String)
parse_define_cmd s = case split_define_sep s of
    Just (lhs_raw, rhs_raw) ->
        let lhs = strip_define (trim lhs_raw)
            rhs = trim rhs_raw
        in case words lhs of
            (name : params) | not (null rhs) -> Just (name, params, rhs)
            _                                -> Nothing
    Nothing -> Nothing
  where
    strip_define str
        | "define " `isPrefixOf` str = trim (drop 7 str)
        | "define"  `isPrefixOf` str = trim (drop 6 str)
        | otherwise                  = str

show_token :: Token -> String
show_token token = case token of
    TSym s
        | null s -> "\"\""
        | any (\c -> isSpace c || c `elem` "[],()\"") s -> "\"" ++ escape_str s ++ "\""
        | otherwise -> s
    TLam v b            -> "λ" ++ v ++ "." ++ show_token b
    TList ts            -> "[" ++ intercalate ", " (map show_token ts) ++ "]"
    TOp s               -> s
    TStackId s          -> s
    TMapId s            -> s
    TPerm idxs          -> "(" ++ intercalate "," (map show idxs) ++ ")"
    TMacroParam p       -> "@" ++ p
    TMacroSpliceParam p -> "#@" ++ p
  where
    escape_str []         = []
    escape_str ('"' : cs) = '\\' : '"' : escape_str cs
    escape_str ('\\': cs) = '\\' : '\\' : escape_str cs
    escape_str (c : cs)   = c : escape_str cs

concat_token :: Token -> String
concat_token tok = case tok of
    TSym s              -> s
    TList ts            -> concatMap concat_token ts
    TLam v b            -> "λ" ++ v ++ "." ++ concat_token b
    TPerm idxs          -> "(" ++ intercalate "," (map show idxs) ++ ")"
    TOp s               -> s
    TStackId s          -> s
    TMapId s            -> s
    TMacroParam p       -> "@" ++ p
    TMacroSpliceParam p -> "#@" ++ p

peano_depth :: Token -> Maybe Int
peano_depth (TList [])  = Just 0
peano_depth (TList [t]) = fmap (+ 1) (peano_depth t)
peano_depth _           = Nothing

show_arity :: Token -> String
show_arity tok = case peano_depth tok of
    Just n  -> show n
    Nothing -> show_token tok

show_im_om :: DisplayMode -> Token -> String
show_im_om RawMode tok = show_token tok
show_im_om ConcatMode tok = concat_token tok

show_stack :: [Token] -> String
show_stack ts = unwords (map show_token (reverse ts))

show_ns :: [Token] -> String
show_ns ns = "... " ++ unwords (map show_token (reverse (take 6 ns)))

sort_map_entries :: Map String Token -> [(String, Token)]
sort_map_entries m = sortBy (comparing (key_ord . fst)) (Map.toList m)
  where
    key_ord k = case readMaybe k :: Maybe Int of
        Just n  -> (0 :: Int, n, k)
        Nothing -> (1 :: Int, 0, k)

show_map_v :: (Token -> String) -> Map String Token -> String
show_map_v f m =
    "[" ++ intercalate ", " [k ++ " -> " ++ f v | (k, v) <- sort_map_entries m] ++ "]"

print_state :: DisplayMode -> State -> IO ()
print_state mode s = do
    let mode_tag = case mode of
            ConcatMode -> "Concat"
            RawMode    -> "Raw"
    putStrLn "==================== Machine State ===================="
    putStrLn $ "Input Stack (IS):   " ++ show_stack s.input_stack
    putStrLn $ "Num Stack (NS):     " ++ show_ns s.num_stack
    putStrLn $ "Quant Stack (QS):   " ++ show_stack s.quant_stack
    putStrLn $ "Wait Stack (WS):    " ++ show_stack s.wait_stack
    putStrLn $ "Output Stack (OS):  " ++ show_stack s.output_stack
    putStrLn $ "-------------------- Maps [" ++ mode_tag ++ "] --------------------"
    putStrLn $ "SM (Sets):          " ++ show_map_v show_token s.smap
    putStrLn $ "AM (Arities):       " ++ show_map_v show_arity s.amap
    putStrLn $ "IM (Restrictors):   " ++ show_map_v (show_im_om mode) s.imap
    putStrLn $ "OM (Scopes):        " ++ show_map_v (show_im_om mode) s.omap
    putStrLn $ "QM (Quantifiers):   " ++ show_map_v show_token s.qmap
    putStrLn $ "EM (Environment):   " ++ show_map_v show_token s.emap
    putStrLn "======================================================="

run_loop :: DisplayMode -> Bool -> Int -> State -> IO (State, Int)
run_loop mode silent step state = case loop_rule state of
    Nothing -> return (state, step)
    Just next_state ->
        if silent
            then run_loop mode silent (step + 1) next_state
            else do
                putStrLn $ "\n[-> Loop Rule Triggered (Step " ++ show step ++ ")]"
                print_state mode next_state
                run_loop mode silent (step + 1) next_state

run_machine :: DisplayMode -> Bool -> Int -> State -> IO (State, Int)
run_machine mode silent step state = case start_rule state of
    Nothing -> do
        unless silent (putStrLn "\n[Execution Finished / Halted]")
        return (state, step)
    Just next_state -> do
        let next_step = step + 1
        if silent
            then do
                (loop_state, final_step) <- run_loop mode silent next_step next_state
                run_machine mode silent final_step loop_state
            else do
                putStrLn $ "\n[-> Start Rule Triggered (Step " ++ show step ++ ")]"
                print_state mode next_state
                (loop_state, final_step) <- run_loop mode silent next_step next_state
                run_machine mode silent final_step loop_state

initial_state :: State
initial_state = State
    { input_stack  = []
    , num_stack    = map (TSym . show) [(0 :: Int)..]
    , quant_stack  = []
    , wait_stack   = []
    , output_stack = []
    , smap         = Map.empty
    , amap         = Map.empty
    , imap         = Map.empty
    , omap         = Map.empty
    , qmap         = Map.empty
    , emap         = Map.empty
    }

trim :: String -> String
trim = dropWhile isSpace . reverse . dropWhile isSpace . reverse

load_macro_file :: MacroEnv -> FilePath -> IO MacroEnv
load_macro_file env path = do
    result <- (Right <$> readFile path) `catch` (\e -> return (Left (e :: IOException)))
    case result of
        Left err -> do
            putStrLn $ "Error reading file '" ++ path ++ "': " ++ show err
            return env
        Right contents -> do
            let ls = filter (\l -> not (null l) && not ("--" `isPrefixOf` l)) (map trim (lines contents))
            foldM load_line env ls
  where
    load_line cur_env line = case parse_define_cmd line of
        Just (name, params, rhs) -> case parse_tokens cur_env params rhs of
            Just [tok] -> do
                putStrLn $ "Loaded macro: " ++ name ++ (if null params then "" else " " ++ unwords params)
                return ((name, MacroDef params tok) : cur_env)
            _ -> do
                putStrLn $ "Error parsing macro '" ++ name ++ "': " ++ line
                return cur_env
        Nothing -> do
            putStrLn $ "Skipped non-definition line: " ++ line
            return cur_env

repl :: DisplayMode -> MacroEnv -> State -> IO ()
repl mode env state = do
    putStrLn "\nReady (:q quit, :r reset, :m toggle IM/OM mode, :s state, :load <file>, :macros, // trace, <name> [args]:=<body>):"
    input_str <- getLine
    let trimmed = trim input_str
    case trimmed of
        ":q" -> putStrLn "Exiting SML Deduction Engine."
        ":r" -> do
            putStrLn "System reset: Stacks and maps cleared (macros & display mode preserved)."
            repl mode env initial_state
        ":m" -> do
            let new_mode = if mode == ConcatMode then RawMode else ConcatMode
            putStrLn $ "Display mode switched to: " ++
                (if new_mode == ConcatMode then "Concat" else "Raw")
            print_state new_mode state
            repl new_mode env state
        ":s" -> do
            print_state mode state
            repl mode env state
        ":macros" -> do
            if null env
                then putStrLn "No macros defined."
                else mapM_ (\(n, MacroDef ps _) ->
                        putStrLn $ "  " ++ n ++ (if null ps then "" else " (" ++ unwords ps ++ ")"))
                     (reverse env)
            repl mode env state
        "" -> repl mode env state
        _ | ":load " `isPrefixOf` trimmed -> do
            let path = trim (drop 6 trimmed)
            new_env <- load_macro_file env path
            repl mode new_env state
          | otherwise -> case parse_define_cmd trimmed of
            Just (name, params, rhs) -> case parse_tokens env params rhs of
                Just [tok] -> do
                    putStrLn $ "Macro defined: " ++ name
                        ++ (if null params then "" else " " ++ unwords params)
                        ++ " := " ++ show_token tok
                    repl mode ((name, MacroDef params tok) : env) state
                _ -> do
                    putStrLn "Error: Failed to parse macro definition."
                    repl mode env state
            Nothing -> do
                let (silent, expr_str) =
                        if "//" `isPrefixOf` trimmed
                            then (False, trim (drop 2 trimmed))
                            else (True, trimmed)
                case parse_tokens env [] expr_str of
                    Nothing -> do
                        putStrLn "Error: Syntax parse failed."
                        repl mode env state
                    Just tokens -> do
                        let state_to_run = state { input_stack = tokens ++ state.input_stack }
                        putStrLn $ "\n>>> Running: " ++ expr_str
                        (final_state, _) <- run_machine mode silent 1 state_to_run
                        putStrLn "\n[Final Output]:"
                        print_state mode final_state
                        repl mode env final_state

main :: IO ()
main = do
    hSetBuffering stdout NoBuffering
    putStrLn "==============================================================="
    putStrLn " SML (Refactored v2.1) Concatenative Semantic Deduction Engine"
    putStrLn "==============================================================="
    repl ConcatMode [] initial_state