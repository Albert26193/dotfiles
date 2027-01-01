;;; albert-keys.el --- VS Code muscle memory on native keymaps -*- lexical-binding: t; -*-

(require 'which-key)
(require 'project)
(require 'flymake)
(require 'diff-mode)
(autoload 'eglot-show-call-hierarchy "eglot" nil t)
(autoload 'eglot-find-implementation "eglot" nil t)
(dolist (command '(dape-watch-dwim dape-repl dape-breakpoint-expression dape-breakpoint-toggle))
  (autoload command "dape" nil t))
(dolist (command '(magit-section-show-level-2-all magit-section-show-level-4-all))
  (autoload command "magit-section" nil t))
(defvar eat-buffer-name)

(defun albert-columns (count)
  (delete-other-windows)
  (dotimes (_ (1- count))
    (split-window-right)
    (balance-windows)))

(defun albert-window-buffer (number move)
  (let ((target (nth (1- number) (window-list nil 'no-minibuf (frame-first-window))))
        (source (current-buffer)) (pos (point)))
    (unless target (user-error "No window %d" number))
    (unless (eq target (selected-window))
      (when move (switch-to-prev-buffer))
      (select-window target)
      (switch-to-buffer source)
      (goto-char pos))))

(defun albert-toggle-window ()
  (interactive)
  (if (one-window-p) (winner-undo) (delete-other-windows)))

(defun albert-copy-path ()
  (interactive)
  (unless buffer-file-name (user-error "No current file"))
  (let* ((root (if-let* ((project (project-current))) (project-root project) default-directory))
         (path (file-relative-name buffer-file-name root)))
    (kill-new path) (message "%s" path)))

(defun albert-copy-markdown ()
  (interactive)
  (let* ((start (if (use-region-p) (region-beginning) (line-beginning-position)))
         (end (if (use-region-p) (region-end) (line-end-position)))
         (file (or buffer-file-name (buffer-name))))
    (kill-new (format "%s:%d-%d\n```%s\n%s\n```"
                      file (line-number-at-pos start) (line-number-at-pos end)
                      (or (file-name-extension file) "") (buffer-substring-no-properties start end)))
    (message "Copied Markdown from %s" (file-name-nondirectory file))))

(defun albert-agent (program)
  "Focus a local project CLI.  Leave sending the selection to the user."
  (let* ((default-directory (if-let* ((project (project-current))) (project-root project) default-directory))
         (name (format "*%s: %s*" program default-directory)))
    (when (file-remote-p default-directory) (user-error "Use SPC k s for a remote project shell"))
    (unless (executable-find program) (user-error "%s is not on PATH" program))
    (when (use-region-p) (albert-copy-markdown))
    (if (get-buffer-process name) (pop-to-buffer name)
      (require 'eat)
      (let ((eat-buffer-name name))
        (eat (if (and (equal program "pi") (not (executable-find "node"))
                      (file-readable-p "~/.nvm/nvm.sh"))
                 ". \"$HOME/.nvm/nvm.sh\" --no-use && nvm use --silent default && exec pi"
               program))))))

(defun albert-git-file ()
  (interactive)
  (call-interactively (if (derived-mode-p 'magit-mode) #'magit-diff-visit-file #'magit-diff-buffer-file)))

(defun albert-git-diff ()
  (interactive)
  (call-interactively (if (derived-mode-p 'magit-mode) #'magit-diff-dwim #'magit-diff-buffer-file)))

(defun albert-change (backward)
  (call-interactively
   (cond ((derived-mode-p 'magit-mode) (if backward #'magit-section-backward #'magit-section-forward))
         ((derived-mode-p 'diff-mode) (if backward #'diff-hunk-prev #'diff-hunk-next))
         (t (if backward #'diff-hl-previous-hunk #'diff-hl-next-hunk)))))

(defun albert-blame ()
  (interactive)
  (if (bound-and-true-p magit-blame-mode) (magit-blame-quit)
    (call-interactively #'magit-blame-addition)))

(defun albert-copy-error ()
  (interactive)
  (if-let* ((diagnostic (car (flymake-diagnostics (line-beginning-position) (line-end-position)))))
      (progn (kill-new (flymake-diagnostic-text diagnostic)) (message "%s" (current-kill 0)))
    (user-error "No diagnostic on this line")))

(defun albert-search ()
  (interactive)
  (consult-ripgrep (if-let* ((project (project-current))) (project-root project) default-directory)
                   (cond ((use-region-p) (buffer-substring-no-properties (region-beginning) (region-end)))
                         ((equal (this-command-keys-vector) (kbd "gf")) (thing-at-point 'symbol t)))))

(defvar albert-leader-map (make-sparse-keymap))
(dolist (group '(("b" "Bookmarks") ("d" "Diff") ("D" "Debug") ("e" "Errors")
                 ("f" "Files") ("g" "Git") ("k" "Agents") ("l" "History")
                 ("m" "Move") ("o" "Header or source") ("p" "Projects")
                 ("R" "References") ("s" "Search") ("w" "Windows")))
  (keymap-set albert-leader-map (car group) (cons (cadr group) (make-sparse-keymap))))

(dolist (entry '(("SPC" consult-imenu) ("@" consult-imenu) ("#" xref-find-apropos)
                 ("/" albert-search) ("t" albert-run-task) ("P" albert-switch-project)
                 ("p a" (lambda () (interactive) (albert-switch-project t)))
                 ("p p" albert-switch-project) ("p f" project-find-file) ("p b" project-switch-to-buffer)
                 ("p d" project-dired) ("p c" project-compile) ("p s" albert-search) ("p k" project-kill-buffers)
                 ("g s" magit-status) ("g d" albert-git-diff) ("g o" albert-git-diff)
                 ("g n" (lambda () (interactive) (albert-change nil))) ("g p" (lambda () (interactive) (albert-change t))) ("g g" albert-git-file)
                 ("g l" magit-log-all) ("g b" magit-branch) ("g c" quit-window)
                 ("l b" albert-blame) ("l P" vc-diff) ("l c" magit-diff-range) ("l h" magit-log-buffer-file)
                 ("d n" (lambda () (interactive) (albert-change nil))) ("d p" (lambda () (interactive) (albert-change t))) ("d c" magit-section-show-level-2-all) ("d s" magit-section-show-level-4-all)
                 ("b b" bookmark-set) ("b l" consult-bookmark) ("b a" list-bookmarks)
                 ("b s" list-bookmarks) ("b e" bookmark-rename) ("b c" bookmark-delete) ("a" consult-bookmark)
                 ("e l" flymake-show-project-diagnostics) ("e n" flymake-goto-next-error)
                 ("e p" flymake-goto-prev-error) ("e e" eldoc-doc-buffer) ("e c" albert-copy-error)
                 ("D b" dape-breakpoint-toggle) ("D e" dape-breakpoint-expression)
                 ("D s" dape) ("D c" dape-repl) ("D w" dape-watch-dwim)
                 ("s o" albert-search) ("s s" consult-line) ("s r" albert-search)
                 ("R r" eglot-show-call-hierarchy) ("R f" xref-find-references)
                 ("R i" (lambda () (interactive) (eglot-show-call-hierarchy 'incoming)))
                 ("R o" (lambda () (interactive) (eglot-show-call-hierarchy 'base))) ("R s" eglot)
                 ("f f" dired-jump) ("f r" revert-buffer) ("f p" project-find-file)
                 ("o o" ff-find-other-file) ("o h" ff-find-other-file-other-window)
                 ("o l" ff-find-other-file-other-window) ("c" albert-copy-path) ("C" albert-copy-path)
                 ("j" consult-imenu) ("J" beginning-of-defun) ("r" beginning-of-defun)
                 ("y" (lambda () (interactive) (albert-agent "yazi")))
                 ("k k" albert-copy-markdown) ("k s" project-shell)
                 ("k d" quit-window) ("w z" albert-toggle-window) ("C-x" albert-toggle-window)
                 ("w o" delete-other-windows) ("w C" delete-window) ("=" balance-windows)
                 ("w p" (lambda () (interactive) (set-window-dedicated-p nil t)))
                 ("w u" (lambda () (interactive) (set-window-dedicated-p nil nil)))
                 ("w h" (lambda () (interactive) (split-window nil nil 'left))) ("w l" split-window-right)
                 ("m l" (lambda () (interactive) (albert-window-buffer (length (window-list)) t)))
                 ("z" (lambda () (interactive) (text-scale-set 0)))))
  (keymap-set albert-leader-map (car entry) (cadr entry)))

(which-key-add-keymap-based-replacements albert-leader-map
  "p a" "Open directory" "g n" "Next change" "g p" "Previous change" "d n" "Next change" "d p" "Previous change"
  "R i" "Incoming calls" "R o" "Outgoing calls" "w h" "Split left" "w p" "Pin" "w u" "Unpin"
  "m l" "Move to last" "z" "Reset zoom" "y" "Yazi")

(dolist (pair '(("k c" . "claude") ("k x" . "codex") ("k a" . "pi")))
  (let ((program (cdr pair)))
    (keymap-set albert-leader-map (car pair) (lambda () (interactive) (albert-agent program)))
    (which-key-add-keymap-based-replacements albert-leader-map (car pair) program)))
(dotimes (index 4)
  (let* ((number (1+ index)) (key (number-to-string number)))
    (keymap-set albert-leader-map key (lambda () (interactive) (albert-columns number)))
    (keymap-set albert-leader-map (concat "w " key) (lambda () (interactive) (albert-window-buffer number nil)))
    (keymap-set albert-leader-map (concat "m " key) (lambda () (interactive) (albert-window-buffer number t)))
    (which-key-add-keymap-based-replacements albert-leader-map key (format "%d columns" number)
      (concat "w " key) (concat "Copy to " key) (concat "m " key) (concat "Move to " key))))

(keymap-global-set "C-c SPC" albert-leader-map)
(keymap-global-set "C-x g" #'magit-status)
(keymap-global-set "C-x p p" #'albert-switch-project)
(keymap-global-set "C-." #'embark-act)
(when (featurep 'evil)
  (with-eval-after-load 'dired
    (evil-define-key* '(normal visual) dired-mode-map (kbd "SPC") albert-leader-map))
  (with-eval-after-load 'magit
    (evil-define-key* '(normal visual) magit-mode-map (kbd "SPC") albert-leader-map))
  (evil-define-key* '(normal visual) 'global
    (kbd "SPC") albert-leader-map (kbd "C-t") #'albert-run-task
    (kbd "TAB") #'next-buffer (kbd "<backtab>") #'previous-buffer
    (kbd "gf") #'albert-search (kbd "ga") #'eglot-show-call-hierarchy
    (kbd "ge") #'xref-find-references)
  (evil-define-key* 'normal 'global
    (kbd "gs") (lambda () (interactive) (kill-new (or (thing-at-point 'symbol t) (user-error "No symbol"))))
    (kbd "gt") #'delete-other-windows (kbd "gT") #'evil-window-top-left
    (kbd "gd") #'xref-find-definitions (kbd "gD") #'xref-find-definitions-other-window
    (kbd "gr") #'xref-find-references (kbd "gh") #'xref-find-references
    (kbd "gi") #'eglot-find-implementation (kbd "K") #'eldoc-doc-buffer
    (kbd "r") #'avy-goto-char-timer (kbd "C-n") #'evil-ex-nohighlight
    (kbd "C-d") (lambda () (interactive) (forward-line 18) (recenter))
    (kbd "C-b") (lambda () (interactive) (forward-line -18) (recenter))
    (kbd "C-w z") #'albert-toggle-window)
  (evil-define-key* 'visual 'global
    (kbd "C-c") #'kill-ring-save (kbd "C-x") #'kill-region (kbd "C-w z") #'albert-toggle-window)
  (evil-define-key* 'insert 'global (kbd "C-n") #'completion-at-point (kbd "C-p") #'completion-at-point))

(provide 'albert-keys)
