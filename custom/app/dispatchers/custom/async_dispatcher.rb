module Custom::AsyncDispatcher
  def listeners
    super + [TindreListener.instance]
  end
end
