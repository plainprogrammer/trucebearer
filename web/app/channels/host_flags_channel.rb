# The host-flag stream's channel: a content-free refresh that tells an open host page its banners changed. Two things admit a subscriber, and
# both are needed: a signed name for this game, and a connection whose account is the game's host account (ApplicationCable::Connection),
# so a seat or a stranger holding a copy of the name is rejected. The name is host_flags:<public id>:<marker>, the marker being the ids of
# the open flags the page was drawn with ("0" for none); the channel streams from the game's stream (host_flags:<public id>) and, when the
# marker is not the current one, sends this one subscriber the same refresh a change broadcasts, so a phone that slept through a change is
# redrawn when it reconnects. It renders nothing and reads the game, its host account and the open flags' ids only (Game#open_flag_marker).
class HostFlagsChannel < Turbo::StreamsChannel
  NAME = /\A(?<stream>host_flags:(?<id>#{Game::PUBLIC_ID_PATTERN})):(?<marker>0|[1-9]\d*(?:-[1-9]\d*)*)\z/

  def subscribed
    name = verified_stream_name_from_params
    match = NAME.match(name) if name.is_a?(String)
    game = match && Game.find_by(public_id: match[:id])
    return reject unless game&.hosted_by?(account_id)

    stream_from match[:stream]
    transmit game.refresh_message unless match[:marker] == game.open_flag_marker
  end
end
