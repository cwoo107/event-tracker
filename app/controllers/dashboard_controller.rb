class DashboardController < ApplicationController
  def index
    @log = EventLog.new(account: Current.account, params: params)

    respond_to do |format|
      format.html { @report = DashboardReport.new(account: Current.account) }
      format.pdf do
        send_data EventLog::PdfDocument.new(@log).render, filename: @log.filename, type: :pdf, disposition: :attachment
      end
    end
  end
end
