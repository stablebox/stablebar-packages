function run(args) {
  const elci = Application("com.dogukanozturk.ulak");
  // Asking an app that isn't running would open it.
  if (!elci.running()) return;
  const [action, phone, notification] = args;
  const options = {};
  if (phone) options.phone = phone;
  if (notification) options.notification = notification;
  elci.perform(action, options);
}
