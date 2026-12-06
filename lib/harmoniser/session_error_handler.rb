module Harmoniser
  class SessionErrorHandler
    def initialize(error_handler:, thread: Thread.main)
      @error_handler = error_handler
      @thread = thread
    end

    def raise(exception)
      @error_handler.handle_error(exception, {description: "Connection is not recoverable"})
      @thread.raise(exception)
    end
  end
end
