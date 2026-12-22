# Changelog

## Unreleased

- Companies, showcases and schools have a page of the application: logo,
  cover, industry, size, followers, website, About text and posts, with
  buttons to follow it or stop, to see its job offers and its people.
  Fixed with it: a tap on a company in the feed opened an error page.
- Profiles: the logo beside a position or a diploma opens the page of the
  company or the school.
- Search appearances (how often your profile came up in searches, where
  the searchers work, what they do, their keywords) on a page of the
  application instead of LinkedIn's web page; also in the menu of Profile
  views.

## 0.5.1

- Links to LinkedIn tapped in other applications (mail, messages) open in
  FishedIn: posts, profiles, jobs and messages on their own pages, the
  rest in the built-in web view.

## 0.5.0

- "New post" in the menu of every page: writes a text post.
- Profiles show the cover picture. Fixed: the cover showed in place of the
  portrait next to some posts, and your own portrait was missing from your
  profile.
- "My profile" in the menu of every page: your profile and your posts. Your
  own posts can be deleted there, and wherever else they show.
- Notifications: a message LinkedIn sends several times is announced once.
- Posts: a button reposts the post, as it is or with your thoughts, and
  removes your repost of it.
- FishedIn is in the sharing menu of Sailfish OS: a link, a picture or a
  document shared from another application goes to contacts in a private
  message.
- Posts: a third button sends the post to contacts in a private message,
  with an optional word. In a conversation, a post sent this way shows
  as a preview (author, start of the text, first picture) and opens on a
  tap.

## 0.4.0

- Profiles: the logo of the company or the school beside each position and
  diploma, and an Activity section with what the member published,
  reposted or reacted to.
- Profiles: the About text shows its first lines and opens on a tap.
- A tap on a picture opens the profile of the person: in the feed, the
  comments, the notifications and the list of conversations.
- Posts: a long press on the like button offers LinkedIn's other reactions
  (celebrate, support, love, insightful, funny); the one chosen shows on the
  button.
- Posts: a reaction can be removed again. LinkedIn refused the removal
  since the first version; a refused reaction now says why under the post.

## 0.3.4

- Notifications carry the icon of FishedIn instead of a generic one.
- The background service was left stopped, until the next restart of the
  phone, by the update from the two former packages: it now starts again.

## 0.3.3

- One package: the background service is now part of `harbour-fishedin`
  (aarch64 and armv7hl), which replaces `fishedin-service`.
- Settings: a switch turns the notifications of the background service off.

## 0.3.2

- New application icon: a tie in the shape of a fish.

## 0.3.1

- Games: no empty band above the bar of the older game pages (Crossclimb).

## 0.3.0

- Translated into 46 languages; the application follows the language of the
  phone (English when there is no translation), and asks LinkedIn for its
  content in that language.
- Games: where the newer web engine (the "next153" packages) is installed,
  the web pages use it; Wend and other recent games need it to show fully.
  A switch in the settings goes back to the standard engine.
- Games: Crossclimb is typed on a fixed row of letters instead of the system
  keyboard, which kept closing and reshaping the page.
- Games: up-to-date list of the day's games, LinkedIn's bars hidden in the
  game pages, swipes left to the game.
- Background service 0.1.1: names a bare attachment in the phone's language.

## 0.2.0

- Every section (feed, network, messaging, notifications, games, jobs,
  search, profile views) is in the pull-down menu of every page.
- Settings: choose which sections are in the bottom bar, and their order.
- New briefcase (jobs) and eye (profile views) icons.
- New application icon (package release 2).

## 0.1.0

- First version: messaging with live notifications, news feed with
  reactions and comments, notifications opened in native pages, network
  (invitations and connections), profiles, people search, profile views,
  jobs, and LinkedIn's daily games in an embedded page.
- Optional `fishedin-service` package: notifications of new messages while
  the application is closed.
