# The About this instance page: the same for every viewer, with no game cookie and no game data.
class AboutController < ApplicationController
  def show
    @info = InstanceInfo.current
    @disclaimer = NoticeText.disclaimer
  end
end
