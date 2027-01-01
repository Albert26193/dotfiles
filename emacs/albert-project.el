;;; albert-project.el --- Project Manager favorites and project.el -*- lexical-binding: t; -*-

(require 'project)
(require 'url-util)

(defun albert-project-path (path)
  ;; Keep TRAMP paths as strings until the user chooses a host.
  (cond ((string-match "\\`vscode-remote://ssh-remote[+]\\([^/]+\\)\\(/.*\\)\\'" path)
         (concat "/ssh:" (match-string 1 path) ":"
                 (decode-coding-string (url-unhex-string (match-string 2 path)) 'utf-8)))
        ((string-match-p "://" path) nil)
        (t (expand-file-name (replace-regexp-in-string "\\`/Users/[^/]+/" "~/" path)))))

(defun albert-project-choices ()
  (let ((file (expand-file-name "projects.json" user-emacs-directory)) choices)
    (when (file-readable-p file)
      (dolist (item (with-temp-buffer
                      (insert-file-contents file)
                      (json-parse-buffer :array-type 'list :object-type 'alist)))
        (when-let* ((enabled (not (eq :false (alist-get 'enabled item))))
                    (path (albert-project-path (alist-get 'rootPath item))))
          (push (cons (format "%-28s %s" (alist-get 'name item) path) path) choices))))
    (dolist (dir (project-known-project-roots))
      (unless (rassoc (directory-file-name dir) choices)
        (push (cons dir dir) choices)))
    (sort choices (lambda (a b) (string-lessp (car a) (car b))))))

(defun albert-switch-project (&optional browse)
  "Open a favorite or known project.  With a prefix, browse for a directory."
  (interactive "P")
  (let* ((choices (unless browse (albert-project-choices)))
         (dir (if choices (cdr (assoc (completing-read "Project: " choices nil t) choices))
                (read-directory-name "Project directory: " nil nil t)))
         (default-directory (file-name-as-directory dir)))
    (unless (file-directory-p dir) (user-error "Missing directory: %s" dir))
    (if-let* ((project (project-current)))
        (progn (project-remember-project project) (project-find-file))
      (dired dir))))

(provide 'albert-project)
