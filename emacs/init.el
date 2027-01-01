;;; init.el --- Shared macOS and Linux setup -*- lexical-binding: t; -*-

(require 'package)
(require 'cl-lib)
(require 'project)
(require 'which-key)

;; Finder-launched Emacs does not inherit the login shell's PATH.
(dolist (dir '("/home/linuxbrew/.linuxbrew/bin" "/usr/local/bin" "/opt/homebrew/bin" "~/.local/bin"))
  (let ((path (expand-file-name dir)))
    (when (and (file-directory-p path) (not (member path (split-string (getenv "PATH") path-separator))))
      (push path exec-path)
      (setenv "PATH" (concat path path-separator (getenv "PATH"))))))

(defconst albert-config-dir (file-name-directory (file-truename (or load-file-name user-init-file))))
(add-to-list 'load-path albert-config-dir)
(setq custom-file (expand-file-name "custom.el" user-emacs-directory))
(load custom-file t t)
(package-initialize)
(defconst albert-packages
  '(evil evil-collection evil-surround magit diff-hl vertico orderless marginalia
    consult embark corfu avy gruber-darker-theme markdown-mode dape eat))

(defun albert-install-packages ()
  "Install missing packages from GNU and NonGNU ELPA."
  (interactive)
  (let ((missing (cl-remove-if #'package-installed-p albert-packages)))
    (when missing
      (package-refresh-contents)
      (dolist (pkg missing) (package-install pkg)))))

(unless noninteractive
  (condition-case err (albert-install-packages)
    (error (display-warning 'emacs (format "%s. Retry with M-x albert-install-packages, then restart."
                                           (error-message-string err))))))

(setq inhibit-startup-screen t
      initial-scratch-message nil
      display-line-numbers-type 'relative
      split-height-threshold nil
      split-width-threshold 120
      ring-bell-function #'ignore
      use-short-answers t
      which-key-idle-delay 0.25
      which-key-sort-order #'which-key-key-order-alpha
      project-switch-commands #'project-find-file
      evil-want-keybinding nil
      evil-want-integration t
      evil-want-C-u-scroll t
      evil-want-C-i-jump nil
      evil-undo-system 'undo-redo
      evil-search-module 'evil-search
      evil-normal-state-cursor '(box "#edd14d")
      evil-visual-state-cursor '(box "#edd14d")
      evil-insert-state-cursor '(bar "#edd14d"))
(setq-default indent-tabs-mode nil tab-width 4)
(menu-bar-mode -1)
(when (fboundp 'tool-bar-mode) (tool-bar-mode -1))
(when (fboundp 'scroll-bar-mode) (scroll-bar-mode -1))
(when (memq 'gruber-darker (custom-available-themes))
  ;; The upstream theme predates Emacs 31's lexical-binding cookie warning.
  (let ((warning-suppress-log-types '((files)))) (load-theme 'gruber-darker t)))
(defun albert-frame-style (frame)
  (when (display-graphic-p frame)
    (with-selected-frame frame
      (when-let* ((font (cl-find-if (lambda (name) (find-font (font-spec :family name)))
                                    '("Aporetic Sans" "Iosevka SS04" "Sarasa Mono SC" "Iosevka"))))
        (set-face-attribute 'default frame :family font :height 130))
      (when (find-font (font-spec :family "Sarasa Mono SC"))
        (set-fontset-font t 'han "Sarasa Mono SC" frame))
      (set-face-attribute 'default frame :background "#282828")
      (set-face-attribute 'line-number frame :foreground "#686868")
      (set-face-attribute 'region frame :background "#145552"))))
(albert-frame-style (selected-frame))
(add-hook 'after-make-frame-functions #'albert-frame-style)
(dolist (hook '(prog-mode-hook text-mode-hook conf-mode-hook))
  (add-hook hook #'display-line-numbers-mode))
(which-key-mode 1)
(winner-mode 1)
(savehist-mode 1)
(save-place-mode 1)
(electric-pair-mode 1)
(when (require 'vertico nil t) (vertico-mode 1))
(when (require 'orderless nil t)
  (setq completion-styles '(orderless basic)
        completion-category-overrides '((file (styles partial-completion basic)))))
(when (require 'marginalia nil t) (marginalia-mode 1))
(when (require 'corfu nil t) (global-corfu-mode 1))
(when (require 'diff-hl nil t)
  (dolist (hook '(prog-mode-hook text-mode-hook conf-mode-hook))
    (add-hook hook (lambda () (unless (file-remote-p default-directory) (diff-hl-mode 1)))))
  (add-hook 'magit-post-refresh-hook #'diff-hl-magit-post-refresh))
(when (require 'evil nil t)
  (evil-set-initial-state 'eat-mode 'emacs)
  (evil-mode 1)
  (when (require 'evil-collection nil t)
    (evil-collection-init '(magit dired help compile xref grep imenu eldoc)))
  (when (require 'evil-surround nil t) (global-evil-surround-mode 1)))
(defun albert-enable-c-lsp ()
  (when (and (not (file-remote-p default-directory)) (project-current)
             (or (executable-find "clangd") (executable-find "ccls")))
    (eglot-ensure)))
(add-hook 'c-mode-common-hook #'albert-enable-c-lsp)
(add-hook 'c-ts-base-mode-hook #'albert-enable-c-lsp)
(require 'albert-project)
(require 'albert-task)
(require 'albert-keys)
