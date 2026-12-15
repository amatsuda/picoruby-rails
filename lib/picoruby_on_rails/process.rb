# Two things Active Support's process parallelization asks of Process that
# mruby lacks, until the mruby fixes reach PicoRuby.

# Process.setproctitle: each forked test worker names itself with it
# ("Rails test worker 0 - (starting)"). mruby-process has it from
# mruby/mruby#8047 (the POSIX port writes the title over the argv
# strings, as CRuby does, so ps shows it). Here the title is answered
# and kept, and ps is not told.
unless Process.respond_to?(:setproctitle)
  module Process
    def self.setproctitle(title)
      title = title.to_s
      @__por_proctitle = title
      title
    end
  end
end

# Only the forking thread lives on in a forked child, as in CRuby. mruby's
# threads are tasks of one VM, which fork(2) copies with the process, so
# the child ran the parent's threads too: the parent's DRb server kept
# accepting in the worker, and the worker's DRb.stop_service joined that
# thread forever. mruby-task-thread ends the other threads in the child
# from mruby/mruby#8048 (it leaves a __task_fork behind, which says
# the fix is in). Until then the same is done here: each other thread's
# task is terminated at once, without its ensure clauses, and the forking
# thread goes on alone.
if Process.respond_to?(:__fork) && !Process.respond_to?(:__task_fork)
  class << Process
    alias __por_fork __fork

    def __fork
      pid = __por_fork
      if pid == 0
        me = Thread.current
        others = Thread.list
        i = 0
        while i < others.size
          th = others[i]
          unless th.equal?(me)
            begin
              task = th.__task
              task.terminate if task
            rescue StandardError
              nil
            end
          end
          i += 1
        end
      end
      pid
    end
  end
end
