;;; tests.el --- Run with emacs -Q --batch -l emacs/init.el -l emacs/tests.el -f ert-run-tests-batch-and-exit -*- lexical-binding: t; -*-

(require 'ert)

(ert-deftest albert-favorites-are-offline ()
  (cl-letf (((symbol-function 'project-known-project-roots) (lambda () nil)))
    (dolist (profile '("mac-common" "mac-work"))
      (let* ((user-emacs-directory (expand-file-name (concat "../" profile "/misc/project-manager/") albert-config-dir))
             (projects (albert-project-choices)))
        (should (cl-some (lambda (p) (string-prefix-p "/ssh:" (cdr p))) projects))
        (should (cl-some (lambda (p) (string-prefix-p (expand-file-name "~/") (cdr p))) projects)))))
  (should (equal (albert-project-path "vscode-remote://ssh-remote+dev/home/a%20b") "/ssh:dev:/home/a b")))

(ert-deftest albert-task-jsonc ()
  (let ((file (make-temp-file "tasks")))
    (unwind-protect
        (progn
          (with-temp-file file
            (insert "{ // comment\n\"tasks\": [ /* block */ {\"label\": \"https://test/*x*/,}\",},],}"))
          (should (equal (albert-read-tasks file) '((tasks ((label . "https://test/*x*/,}")))))))
      (delete-file file))))

(ert-deftest albert-task-variables ()
  (let ((cache (make-hash-table :test #'equal))
        (default-directory "/ssh:dev:/tmp/a b/")
        (calls 0))
    (cl-letf (((symbol-function 'albert-task-input) (lambda (&rest _) (cl-incf calls) "demo")))
      (should (equal (albert-task-expand "${workspaceFolder}/${input:id}/${input:id}" nil cache)
                     "/tmp/a b/demo/demo"))
      (should (= calls 1))
      (should (equal (albert-task-expand '((value . "*") (quoting . "strong")) nil cache) "*"))
      (should-error (albert-task-expand "${command:unsupported}" nil cache) :type 'user-error))))

(ert-deftest albert-task-template ()
  (let* ((default-directory (make-temp-file "emacs-task" t))
         (task-file (expand-file-name "../albert-scripts/assets/demo.vsc.json" albert-config-dir))
         (count 0))
    (unwind-protect
        (cl-letf (((symbol-function 'project-current) (lambda (&rest _) nil))
                  ((symbol-function 'albert-task-input) (lambda (&rest _) "test topic"))
                  ((symbol-function 'albert-vsc-task)
                   (lambda (cmd args)
                     (should (string-suffix-p "/bin/vsc-task" cmd))
                     (should (string-prefix-p "vsc." (car args)))
                     (cl-incf count))))
          (dolist (task (alist-get 'tasks (albert-read-tasks task-file)))
            (cl-letf (((symbol-function 'completing-read) (lambda (&rest _) (alist-get 'label task))))
              (albert-run-task)))
          (should (= count 11)))
      (delete-directory default-directory))))

(ert-deftest albert-panel-bindings ()
  (save-window-excursion
    (dired albert-config-dir)
    (should (eq (key-binding (kbd "SPC p p")) 'albert-switch-project))
    (magit-status-setup-buffer albert-config-dir)
    (should (eq (key-binding (kbd "SPC g s")) 'magit-status))
    (should (eq (key-binding (kbd "s")) 'magit-stage))
    (should (eq (key-binding (kbd "c")) 'magit-commit))))

(ert-deftest albert-leader-bindings ()
  (with-temp-buffer
    (emacs-lisp-mode)
    (evil-normal-state)
    (dolist (binding '(("SPC g s" magit-status) ("SPC p p" albert-switch-project)
                       ("SPC t" albert-run-task) ("C-t" albert-run-task) ("SPC /" albert-search)
                       ("SPC SPC" consult-imenu) ("gd" xref-find-definitions)))
      (should (eq (key-binding (kbd (car binding))) (cadr binding))))
    (evil-insert-state)
    (should (eq (key-binding (kbd "SPC")) 'self-insert-command))))
